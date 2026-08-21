"""Phase 1 command-line prototype.

Validates the whole pipeline end to end -- parse, detect language, chunk,
synthesise, encode -- and prints the timing numbers that decide whether the app
is viable on this hardware.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import tempfile
import time
from pathlib import Path

from .audio import ChapterAudio, build_m4b, encode_mp3, write_wav, zip_files
from .book import Book
from .epub import extract_epub
from .errors import AudiobookError, UnsupportedFileError
from .language import SUPPORTED, normalise_code
from .markdown import SUFFIXES as MARKDOWN_SUFFIXES, extract_markdown
from .pdf import extract_pdf
from .synth import DEFAULT_SPEED, SPEED_PRESETS, Speaker, synthesise_book
from .voices import (VOICE_DIR, check_for_updates, ensure_voice, list_installed,
                     voice_for_language)

LANGUAGE_NAMES = {"sk": "Slovak", "en": "English"}


def main(argv: list[str] | None = None) -> int:
    args = _parse_args(argv if argv is not None else sys.argv[1:])
    try:
        if args.command == "voices":
            return _run_voices(args)
        return _run_convert(args)
    except AudiobookError as error:
        print(f"\n{error.message}\n{error.suggestion}", file=sys.stderr)
        return 2


def _parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        prog="audiobookify",
        description="Turn an EPUB or PDF into an audiobook, entirely on this Mac.",
    )
    subparsers = parser.add_subparsers(dest="command")

    convert = subparsers.add_parser("convert", help="turn a book into an audiobook")
    _add_convert_arguments(convert)

    voices = subparsers.add_parser(
        "voices", help="download voices ahead of time and check for updates")
    voices.add_argument("--download", action="append", default=[], metavar="LANGUAGE",
                        help="download the voice for a language (sk, en); repeatable")
    voices.add_argument("--check-updates", action="store_true",
                        help="report whether newer voices are published")
    voices.add_argument("--voice-dir", default=str(VOICE_DIR))

    if not argv:
        parser.print_help()
        raise SystemExit(0)
    # `audiobookify book.epub` keeps working without typing `convert`.
    if argv[0] not in {"convert", "voices", "-h", "--help"}:
        argv = ["convert", *argv]

    return parser.parse_args(argv)


def _add_convert_arguments(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("input", help="path to a .epub, .pdf or .md file")
    parser.add_argument("-o", "--out", default="out", help="output directory")
    parser.add_argument("--speed", default=DEFAULT_SPEED, choices=sorted(SPEED_PRESETS),
                        help="reading speed preset")
    parser.add_argument("--language", default="", choices=["", *SUPPORTED],
                        help="override the detected language")
    parser.add_argument("--m4b", action="store_true",
                        help="produce a single M4B with chapter markers instead of a zip of MP3s")
    parser.add_argument("--offline", action="store_true",
                        help="fail rather than download a missing voice")
    parser.add_argument("--voice-dir", default=str(VOICE_DIR))
    parser.add_argument("--max-chapters", type=int, default=0,
                        help="stop after N chapters (prototype testing only)")
    parser.add_argument("--max-characters", type=int, default=0,
                        help="truncate each chapter to N characters (prototype testing only)")
    parser.add_argument("--parse-only", action="store_true",
                        help="extract text and report structure without synthesising")
    parser.add_argument("--stats-json", default="",
                        help="also write the timing report to this JSON file")


def _run_voices(args: argparse.Namespace) -> int:
    directory = Path(args.voice_dir)

    for language in args.download:
        code = normalise_code(language) or language
        name = voice_for_language(code)
        print(f"Getting the {LANGUAGE_NAMES.get(code, code)} voice ready...")
        ensure_voice(name, directory)
        print(f"  ready: {name}")

    installed = list_installed(directory)
    print(f"\nVoices ready to use offline ({len(installed)}):")
    for name in installed:
        print(f"  {name}")
    if not installed:
        print("  none yet")

    if args.check_updates:
        status = check_for_updates(directory)
        print()
        if status.offline:
            print("Couldn't check for updates right now - no connection.")
            print("Books can still be made with the voices already installed.")
        elif status.has_work:
            for name in status.missing:
                print(f"  not installed yet: {name}")
            for name in status.outdated:
                print(f"  an update is available: {name}")
        else:
            print("Everything is up to date.")
    return 0


def _run_convert(args: argparse.Namespace) -> int:
    os.makedirs(args.out, exist_ok=True)
    voice_dir = Path(args.voice_dir)

    parse_started = time.monotonic()
    book = _parse(args.input)
    parse_seconds = time.monotonic() - parse_started

    override = normalise_code(args.language)
    if override:
        book.language = override
    book = _trim(book, args.max_chapters, args.max_characters)

    print(f"Book:      {book.title}")
    print(f"Author:    {book.author}")
    print(f"Language:  {LANGUAGE_NAMES.get(book.language, book.language)}"
          f"{' (chosen by you)' if override else ' (detected)'}")
    print(f"Chapters:  {len(book.chapters)}")
    print(f"Characters:{book.total_characters:>9,}")
    print(f"Source:    {'scanned pages, read with OCR' if book.was_scanned else 'text'}")
    print(f"Parse:     {parse_seconds:.1f}s")

    if args.parse_only:
        for index, chapter in enumerate(book.chapters, start=1):
            print(f"  {index:>3}. {chapter.title[:60]:<60} {len(chapter.text):>8,} chars")
        return 0

    print(f"Speed:     {args.speed}\nGetting the voice ready...")
    load_started = time.monotonic()
    speaker = Speaker.for_language(book.language, voice_dir,
                                   allow_download=not args.offline,
                                   on_progress=lambda message: print(f"  {message}"))
    load_seconds = time.monotonic() - load_started
    print(f"Ready in {load_seconds:.1f}s at {speaker.sample_rate} Hz\n")

    result = synthesise_book(book, speaker, speed=args.speed, on_progress=_progress)
    print()

    with tempfile.TemporaryDirectory() as work:
        chapter_audio = []
        for index, (title, samples) in enumerate(result.chapters, start=1):
            wav_path = os.path.join(work, f"{index:03d}.wav")
            duration = write_wav(wav_path, samples, result.sample_rate)
            chapter_audio.append(ChapterAudio(title=title, wav_path=wav_path,
                                              duration_seconds=duration))

        encode_started = time.monotonic()
        outputs = (_write_m4b(book, chapter_audio, args.out, result.sample_rate)
                   if args.m4b
                   else _write_mp3_zip(book, chapter_audio, args.out, result.sample_rate))
        encode_seconds = time.monotonic() - encode_started

    report = _report(book, result, parse_seconds, load_seconds, encode_seconds,
                     outputs, speaker.name, args.speed)
    _print_report(report)
    if args.stats_json:
        with open(args.stats_json, "w", encoding="utf-8") as handle:
            json.dump(report, handle, indent=2)
    return 0


def _parse(path: str) -> Book:
    lower = path.lower()
    if lower.endswith(".epub"):
        return extract_epub(path)
    if lower.endswith(".pdf"):
        return extract_pdf(path, on_ocr_page=_ocr_progress)
    if lower.endswith(MARKDOWN_SUFFIXES):
        return extract_markdown(path)
    raise UnsupportedFileError()


def _trim(book: Book, max_chapters: int, max_characters: int) -> Book:
    if max_chapters > 0:
        book.chapters = book.chapters[:max_chapters]
    if max_characters > 0:
        for chapter in book.chapters:
            chapter.text = chapter.text[:max_characters]
    return book


def _write_mp3_zip(book: Book, chapters: list[ChapterAudio], out_dir: str,
                   sample_rate: int) -> list[str]:
    mp3_dir = os.path.join(out_dir, _slug(book.title))
    os.makedirs(mp3_dir, exist_ok=True)

    mp3_paths = []
    for index, chapter in enumerate(chapters, start=1):
        mp3_path = os.path.join(mp3_dir, f"{index:02d} {_slug(chapter.title)}.mp3")
        encode_mp3(chapter.wav_path, mp3_path, title=chapter.title,
                   book_title=book.title, author=book.author,
                   track=index, total=len(chapters), sample_rate=sample_rate)
        mp3_paths.append(mp3_path)

    zip_path = os.path.join(out_dir, f"{_slug(book.title)}.zip")
    zip_files(mp3_paths, zip_path)
    return [*mp3_paths, zip_path]


def _write_m4b(book: Book, chapters: list[ChapterAudio], out_dir: str,
               sample_rate: int) -> list[str]:
    m4b_path = os.path.join(out_dir, f"{_slug(book.title)}.m4b")
    build_m4b(chapters, m4b_path, book_title=book.title, author=book.author,
              cover=book.cover, cover_mime=book.cover_mime, sample_rate=sample_rate)
    return [m4b_path]


def _report(book, result, parse_seconds, load_seconds, encode_seconds, outputs,
            voice_name, speed) -> dict:
    words = sum(len(chapter.text.split()) for chapter in book.chapters)
    audio_seconds = result.total_audio_seconds
    return {
        "book": {"title": book.title, "author": book.author,
                 "language": book.language,
                 "chapters": len(book.chapters),
                 "characters": book.total_characters,
                 "words": words,
                 "scanned": book.was_scanned},
        "voice": {"name": voice_name, "speed_preset": speed},
        "timing": {
            "parse_seconds": round(parse_seconds, 2),
            "voice_ready_seconds": round(load_seconds, 2),
            "synthesis_seconds": round(result.total_synthesis_seconds, 2),
            "encode_seconds": round(encode_seconds, 2),
            "total_seconds": round(parse_seconds + load_seconds
                                   + result.total_synthesis_seconds + encode_seconds, 2),
        },
        "audio": {
            "sample_rate": result.sample_rate,
            "duration_seconds": round(audio_seconds, 2),
            "realtime_factor": round(result.realtime_factor, 2),
            "words_per_minute": round(words / audio_seconds * 60) if audio_seconds else 0,
        },
        "chapters": [
            {"title": timing.title, "chunks": timing.chunk_count,
             "synthesis_seconds": round(timing.synthesis_seconds, 2),
             "audio_seconds": round(timing.audio_seconds, 2),
             "realtime_factor": round(timing.realtime_factor, 2)}
            for timing in result.timings
        ],
        "outputs": outputs,
    }


def _print_report(report: dict) -> None:
    print("Per chapter")
    for chapter in report["chapters"]:
        print(f"  {chapter['title'][:44]:<44} {chapter['chunks']:>4} chunks  "
              f"{chapter['synthesis_seconds']:>7.1f}s -> "
              f"{_hms(chapter['audio_seconds'])}  {chapter['realtime_factor']:>5.1f}x")

    timing, audio = report["timing"], report["audio"]
    print("\nTotals")
    print(f"  Parse            {timing['parse_seconds']:>8.1f}s")
    print(f"  Voice ready      {timing['voice_ready_seconds']:>8.1f}s")
    print(f"  Synthesis        {timing['synthesis_seconds']:>8.1f}s")
    print(f"  Encode           {timing['encode_seconds']:>8.1f}s")
    print(f"  Total            {timing['total_seconds']:>8.1f}s")
    print(f"  Audio produced   {_hms(audio['duration_seconds']):>9}")
    print(f"  Realtime factor  {audio['realtime_factor']:>8.1f}x "
          f"(seconds of audio per second of work)")
    print(f"  Reading pace     {audio['words_per_minute']:>8} words per minute")
    print("\nWrote")
    for path in report["outputs"]:
        print(f"  {path}")


def _progress(title: str, index: int, total: int) -> None:
    bar = f"  {title[:38]:<38} {index:>4}/{total}"
    print(bar, end="\r", flush=True)
    if index == total:
        print(bar)


def _ocr_progress(page: int, total: int) -> None:
    print(f"  Reading the pages first, this book is scanned  {page:>4}/{total}",
          end="\r", flush=True)
    if page == total:
        print()


def _hms(seconds: float) -> str:
    seconds = int(round(seconds))
    return f"{seconds // 3600:d}:{seconds % 3600 // 60:02d}:{seconds % 60:02d}"


def _slug(value: str) -> str:
    value = re.sub(r"[^\w\s-]", "", value, flags=re.UNICODE).strip()
    return re.sub(r"\s+", " ", value)[:60] or "Audiobook"


if __name__ == "__main__":
    sys.exit(main())
