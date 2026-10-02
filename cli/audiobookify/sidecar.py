"""The process the Mac app talks to.

Protocol: newline-delimited JSON. One request object per line on stdin, a
stream of event objects on stdout, each flushed the moment it is written so the
progress bar moves in real time.

Chosen over a localhost HTTP server deliberately: there is no port to collide,
nothing listening for anything else on the machine to find, no authentication
question to get wrong, and the sidecar dies with its parent.

The process is long-lived, so the voice stays loaded between conversions.

    -> {"command": "convert", "input": "/…/kniha.epub", "output_dir": "/…"}
    <- {"event": "parsed",   "title": "…", "chapters": 12, "language": "sk"}
    <- {"event": "progress", "fraction": 0.31, "seconds_remaining": 94.2, …}
    <- {"event": "done",     "outputs": ["/…/kniha.zip"], …}
"""

from __future__ import annotations

import json
import os
import queue
import sys
import tempfile
import threading
import time
import traceback
from pathlib import Path
from typing import Any

from .audio import ChapterAudio, build_m4b, encode_mp3, write_wav
from .audio import FfmpegError, zip_files
from .book import Book, select_chapters
from .chunking import Chunk, chunk_text
from .epub import extract_epub
from .errors import AudiobookError, UnsupportedFileError
from .estimate import Progress
from .jobs import (CANCELLED, CONVERTING, DONE, FAILED, MAX_CONCURRENT,
                   READING, SAVING, Job, JobBoard, JobRunner)
from .language import normalise_code
from .library import AUDIO_SUFFIXES, LIBRARY_DIR, list_library, write_manifest
from .markdown import SUFFIXES as MARKDOWN_SUFFIXES, extract_markdown
from .pdf import extract_pdf
from .speech import speak
from .synth import DEFAULT_SPEED, gpu_turn, pause_after, speaker_for
from .voicechoice import DEFAULT_CHOICE, resolve_choice, resolve_steps
from .voiceprep import ensure_engine, voice_installed, voices_status
from .voices import (VOICE_DIR, check_for_updates, ensure_voice, is_installed,
                     list_installed, voice_for_language)

SUPPORTED_SUFFIXES = (".epub", ".pdf", *MARKDOWN_SUFFIXES)
#: How often to emit a progress event, in seconds. Faster than this just makes
#: the UI redraw for no visible benefit.
PROGRESS_INTERVAL = 0.25


class Cancelled(Exception):
    """Raised inside the conversion loop when the app asks us to stop."""


class Sidecar:
    def __init__(self, out=sys.stdout, voice_dir: Path = VOICE_DIR,
                 workers: int | None = None) -> None:
        self._out = out
        self._voice_dir = voice_dir
        self._lock = threading.Lock()
        # One voice per worker thread, not one shared between them. A shared
        # voice serialises on piper's phonemiser and gives back most of what
        # running in parallel buys. The cost is one copy of the voice per
        # worker, roughly 400 MB each.
        self._local = threading.local()
        self._board = JobBoard(on_change=self._announce_job)
        self._runner = JobRunner(self._board, self._run_job,
                                 workers=workers if workers is not None
                                 else MAX_CONCURRENT)

    # ---------------------------------------------------------------- output

    def emit(self, event: str, **fields: Any) -> None:
        """One event, one line, flushed. The lock keeps lines from interleaving."""
        with self._lock:
            self._out.write(json.dumps({"event": event, **fields},
                                       ensure_ascii=False) + "\n")
            self._out.flush()

    def _fail(self, error: AudiobookError) -> None:
        self.emit("error", message=error.message, suggestion=error.suggestion)

    # ----------------------------------------------------------------- loop

    def run(self, stdin=sys.stdin) -> int:
        """Read requests on a background thread, execute them on this one.

        Cancel is the reason for the split: a conversion occupies the executing
        thread for minutes, and a `cancel` that can only be read after it
        finishes is not a cancel at all. The reader thread handles cancel
        inline, the moment it arrives, and queues everything else.
        """
        self.emit("ready", protocol=1)

        requests: queue.Queue[dict | None] = queue.Queue()
        reader = threading.Thread(target=self._read_requests, args=(stdin, requests),
                                  daemon=True)
        reader.start()

        while True:
            request = requests.get()
            if request is None:
                return 0
            self._dispatch(request.get("command", ""), request)

    def _read_requests(self, stdin, requests: "queue.Queue[dict | None]") -> None:
        for line in stdin:
            line = line.strip()
            if not line:
                continue
            try:
                request = json.loads(line)
                if not isinstance(request, dict):
                    raise ValueError("request must be an object")
            except ValueError:
                # A malformed line must never take the process down; the app
                # would lose a loaded voice and every queued conversion.
                self.emit("error",
                          message="Something went wrong talking to the converter.",
                          suggestion="Please try again.")
                continue

            command = request.get("command", "")
            if command == "cancel":
                # Handled here rather than queued, so it takes effect during the
                # conversion it is meant to stop.
                self._board.cancel(request.get("job"))
                continue
            if command == "quit":
                requests.put(None)
                return
            requests.put(request)
        requests.put(None)

    def _dispatch(self, command: str, request: dict) -> None:
        handlers = {
            "status": self._status,
            "prepare": self._prepare,
            "inspect": self._inspect,
            "convert": self._convert,
            "check_updates": self._check_updates,
            "library": self._library,
            "jobs": self._jobs,
            "clear_finished": self._clear_finished,
            "package": self._package,
        }
        handler = handlers.get(command)
        if handler is None:
            self.emit("error",
                      message="Something went wrong talking to the converter.",
                      suggestion="Please try again.")
            return

        try:
            handler(request)
        except Cancelled:
            self.emit("cancelled")
        except AudiobookError as error:
            self._fail(error)
        except FfmpegError as error:
            # `detail` is for the log, never for the reader. Without it an
            # encoding failure is undiagnosable from the outside.
            self.emit("error",
                      message="The audio couldn't be saved.",
                      suggestion="Make sure there's enough free space on the "
                                 "disk, then try again.",
                      detail=str(error)[:1500])
        except Exception:  # noqa: BLE001 - last line of defence; never die silently
            self.emit("error",
                      message="Something unexpected went wrong.",
                      suggestion="Please try again. If it keeps happening, try "
                                 "a different book.",
                      detail=traceback.format_exc(limit=4))

    # ------------------------------------------------------------- commands

    def _status(self, _request: dict) -> None:
        self.emit(
            "status",
            installed=list_installed(self._voice_dir),
            ready={code: is_installed(voice_for_language(code), self._voice_dir)
                   for code in ("sk", "en")},
            voices=voices_status(self._voice_dir),
        )

    def _prepare(self, request: dict) -> None:
        for wanted in request.get("voices") or []:
            language = normalise_code(wanted.get("language") or "") or "en"
            choice = resolve_choice(wanted.get("voice"), language)
            if not voice_installed(choice, language, self._voice_dir):
                self._prepare_voice(language, choice)
        languages = (request.get("languages")
                     or ([] if request.get("voices") else ["sk", "en"]))
        for language in languages:
            code = normalise_code(language) or language
            name = voice_for_language(code)
            if is_installed(name, self._voice_dir):
                continue
            self.emit("preparing", language=code)

            last = [0.0]

            def report(downloaded: int, total: int | None) -> None:
                # Throttled: the reader gains nothing from more than a few
                # updates a second, and each one is a line of JSON.
                now = time.monotonic()
                if now - last[0] < PROGRESS_INTERVAL and downloaded != total:
                    return
                last[0] = now
                self.emit("preparing", language=code,
                          downloaded_bytes=downloaded, total_bytes=total,
                          fraction=round(downloaded / total, 4) if total else None)

            ensure_voice(name, self._voice_dir, on_bytes=report)
            self.emit("prepared", language=code)
        self._status(request)

    def _prepare_voice(self, language: str, choice: str) -> None:
        last = [0.0]

        def report(downloaded: int, total: int | None) -> None:
            now = time.monotonic()
            if now - last[0] < PROGRESS_INTERVAL and downloaded != total:
                return
            last[0] = now
            self.emit("preparing", language=language, voice=choice,
                      downloaded_bytes=downloaded, total_bytes=total,
                      fraction=round(downloaded / total, 4) if total else None)

        self.emit("preparing", language=language, voice=choice)
        ensure_engine(choice, language, self._voice_dir, True, report)
        self.emit("prepared", language=language, voice=choice)

    def _check_updates(self, _request: dict) -> None:
        status = check_for_updates(self._voice_dir)
        self.emit("updates", offline=status.offline, checked=status.checked,
                  outdated=list(status.outdated), missing=list(status.missing))

    def _announce_job(self, job: Job) -> None:
        self.emit("job", **job.as_dict())

    def _jobs(self, _request: dict) -> None:
        self.emit("jobs", jobs=[job.as_dict() for job in self._board.all()])

    def _clear_finished(self, _request: dict) -> None:
        self._board.forget_settled()
        self._jobs(_request)

    def _library(self, request: dict) -> None:
        directory = Path(request.get("directory") or LIBRARY_DIR)
        self.emit("library",
                  directory=str(directory),
                  books=[entry.as_dict() for entry in list_library(directory)])

    def _package(self, request: dict) -> None:
        """Zip a chapter folder so it can be handed to another app.

        Done on demand rather than beside every conversion: a permanent zip
        doubles the disk each book costs and puts a second item in the library
        for something that is only ever wanted at the moment of sharing.
        """
        folder = Path(request["folder"])
        # `library.AUDIO_SUFFIXES`, never a second list. A hand-rolled copy here
        # omitted `.m4b`, so every joined audiobook answered the share button
        # with an error about choosing a different input file.
        audio = sorted(path for path in folder.iterdir()
                       if path.is_file() and path.suffix.lower() in AUDIO_SUFFIXES)
        if not audio:
            raise UnsupportedFileError()

        # One file is already one shareable thing. Zipping it would double the
        # disk and the wait, and arrive at the other end as something to unpack.
        if len(audio) == 1:
            self.emit("packaged", path=str(audio[0]), folder=str(folder))
            return

        zip_path = Path(tempfile.gettempdir()) / f"{folder.name}.zip"
        zip_files([str(path) for path in audio], str(zip_path))
        self.emit("packaged", path=str(zip_path), folder=str(folder))

    def _inspect(self, request: dict) -> None:
        book = self._parse(request["input"])
        self.emit("parsed", **_describe(book))

    def _convert(self, request: dict) -> None:
        """Queue a conversion and return at once.

        The dispatcher must stay free: a conversion takes minutes, and blocking
        here would stop the app queueing a second book, asking for the library,
        or cancelling anything until the first one finished.
        """
        job = self._board.add(
            source=request["input"],
            output_dir=str(request.get("output_dir") or LIBRARY_DIR),
            speed=request.get("speed") or DEFAULT_SPEED,
            single_file=bool(request.get("single_file")),
            language=request.get("language") or None,
            chapters=request.get("chapters"),
            allow_download=bool(request.get("allow_download", True)),
            voice=request.get("voice") or DEFAULT_CHOICE,
            natural_steps=resolve_steps(request.get("natural_steps")),
        )
        self._runner.submit(job)

    def _run_job(self, job: Job) -> None:
        """One conversion, start to finish, on a worker thread."""
        started = time.monotonic()
        work_dir = None
        try:
            self._board.update(job.id, state=READING, message="Opening the book")
            book = self._parse(job.source, job)

            override = normalise_code(job.language or "")
            if override:
                book.language = override
            self._board.update(job.id, title=book.title, author=book.author,
                               chapter_count=len(book.chapters),
                               scanned=book.was_scanned)

            book.chapters = select_chapters(book.chapters, job.chapters)
            self._raise_if_cancelled(job)

            choice = resolve_choice(job.voice, book.language)
            self._board.update(job.id, state=CONVERTING, voice=choice,
                               message="Getting the voice ready")
            self._ensure_voice(job, choice, book.language)

            chapters = [(chapter.title, chunk_text(chapter.text, language=book.language))
                        for chapter in book.chapters]
            total_characters = sum(len(chunk.text) for _t, chunks in chapters
                                   for chunk in chunks) or 1

            output_dir = Path(job.output_dir)
            output_dir.mkdir(parents=True, exist_ok=True)
            work_dir = output_dir / f".{_slug(book.title)}-{job.id}-working"
            work_dir.mkdir(parents=True, exist_ok=True)

            def waiting() -> None:
                self._board.update(job.id, message="Waiting for the other book to finish")

            with gpu_turn(choice, book.language, on_wait=waiting):
                speaker = self._speaker(book.language, choice, job.natural_steps)
                rendered = self._synthesise(job, chapters, speaker, job.speed,
                                            total_characters, started, work_dir,
                                            book.language)

            self._board.update(job.id, state=SAVING, fraction=1.0,
                               message="Saving the audiobook")
            outputs = self._write_outputs(book, rendered, output_dir,
                                          speaker.sample_rate,
                                          single_file=job.single_file)

            # Tidy up *before* announcing the book, not in the `finally` after
            # it. The working folder lives inside the library, and saying "ready
            # to listen to" while it is still there means the app can refresh
            # the library and find a folder that is about to vanish. It also
            # left an orphan behind for good if the app quit in that window.
            _remove_tree(work_dir)
            work_dir = None

            self._board.update(
                job.id, state=DONE, fraction=1.0, seconds_remaining=0.0,
                message="Ready to listen to",
                outputs=[str(path) for path in outputs],
                audio_seconds=sum(item.duration_seconds for item in rendered))

        except Cancelled:
            self._board.update(job.id, state=CANCELLED, message="Stopped")
        except AudiobookError as error:
            self._fail_job(job, error.message, error.suggestion)
        except FfmpegError as error:
            self._fail_job(job, "The audio couldn't be saved.",
                           "Make sure there's enough free space on the disk, "
                           "then try again.", detail=str(error)[:1500])
        except Exception:  # noqa: BLE001 - a worker must never die silently
            self._fail_job(job, "Something unexpected went wrong.",
                           "Please try again. If it keeps happening, try a "
                           "different book.", detail=traceback.format_exc(limit=4))
        finally:
            if work_dir is not None:
                _remove_tree(work_dir)

    def _fail_job(self, job: Job, message: str, suggestion: str,
                  detail: str = "") -> None:
        self._board.update(job.id, state=FAILED, message=message,
                           error={"message": message, "suggestion": suggestion,
                                  "detail": detail})

    def _raise_if_cancelled(self, job: Job) -> None:
        if self._board.is_cancelled(job.id):
            raise Cancelled()

    # -------------------------------------------------------------- helpers

    def _parse(self, path_value: str, job: Job | None = None) -> Book:
        path = Path(path_value).expanduser()
        if path.suffix.lower() not in SUPPORTED_SUFFIXES:
            raise UnsupportedFileError()

        if path.suffix.lower() == ".epub":
            return extract_epub(str(path))

        if path.suffix.lower() in MARKDOWN_SUFFIXES:
            return extract_markdown(str(path))

        def on_ocr_page(page: int, total: int) -> None:
            # Scanned books are normal, not a failure. The wording matters.
            if job is not None:
                self._board.update(
                    job.id, scanned=True,
                    message="Reading the pages first, this book is scanned",
                    fraction=page / total if total else 0.0)

        return extract_pdf(str(path), on_ocr_page=on_ocr_page)

    def _ensure_voice(self, job: Job, choice: str, language: str) -> None:
        last = [0.0]

        def report(downloaded: int, total: int | None) -> None:
            now = time.monotonic()
            if now - last[0] < PROGRESS_INTERVAL and downloaded != total:
                return
            last[0] = now
            percent = f", {int(downloaded / total * 100)}%" if total else ""
            self._board.update(job.id, message=f"Getting the voice ready{percent}")

        ensure_engine(choice, language, self._voice_dir, job.allow_download, report)

    def _speaker(self, language: str, choice: str, steps: int):
        """One voice per worker thread, cached for the life of that thread."""
        cache = getattr(self._local, "speakers", None)
        if cache is None:
            cache = self._local.speakers = {}
        key = (language, choice, steps)
        if key not in cache:
            cache[key] = speaker_for(language, choice, self._voice_dir, True, steps)
        return cache[key]

    def _synthesise(self, job, chapters, speaker, preset, total_characters,
                    started, work_dir, language: str) -> list[ChapterAudio]:
        import numpy as np


        rendered: list[ChapterAudio] = []
        done_characters = 0
        last_emit = 0.0

        for index, (title, chunks) in enumerate(chapters, start=1):
            spoken_chunks = [Chunk(title.rstrip(".") + "."), *chunks]
            segments: list[np.ndarray] = []

            for position, chunk in enumerate(spoken_chunks, start=1):
                self._raise_if_cancelled(job)
                text = speak(chunk.text.replace("\n", " ").strip(), language)
                if not text:
                    continue

                segments.append(speaker.say_preset(text, preset))
                pause = pause_after(chunk, is_title=position == 1)
                segments.append(np.zeros(int(speaker.sample_rate * pause),
                                         dtype=np.float32))
                if position > 1:
                    done_characters += len(chunk.text)

                now = time.monotonic()
                if now - last_emit >= PROGRESS_INTERVAL:
                    last_emit = now
                    self._report(job, title, done_characters, total_characters,
                                 now - started)

            audio = (np.concatenate(segments) if segments
                     else np.zeros(0, dtype=np.float32))
            wav_path = work_dir / f"{index:03d}.wav"
            duration = write_wav(str(wav_path), audio, speaker.sample_rate)
            rendered.append(ChapterAudio(title=title, wav_path=str(wav_path),
                                         duration_seconds=duration))

        self._report(job, chapters[-1][0] if chapters else "",
                     total_characters, total_characters,
                     time.monotonic() - started)
        return rendered

    def _report(self, job, chapter, done, total, elapsed) -> None:
        progress = Progress(characters_done=done, characters_total=total,
                            elapsed_seconds=elapsed)
        self._board.update(job.id, fraction=progress.fraction,
                           seconds_remaining=progress.seconds_remaining,
                           message=f"Reading {chapter}" if chapter else "Reading")

    def _write_outputs(self, book: Book, rendered: list[ChapterAudio],
                       output_dir: Path, sample_rate: int,
                       single_file: bool) -> list[Path]:
        """Every audiobook becomes one folder, whichever shape it is inside.

        Chapters get numbered MP3s; a single-file book gets one M4B. Keeping
        both in a folder of their own means the library is simply "the folders
        in here", and the reader sees one tidy item per book rather than a
        folder for some books and a loose file for others.
        """
        folder = _unique_folder(output_dir, _slug(book.title))
        folder.mkdir(parents=True, exist_ok=True)

        if single_file:
            m4b_path = folder / f"{_slug(book.title)}.m4b"
            build_m4b(rendered, str(m4b_path), book_title=book.title,
                      author=book.author, cover=book.cover,
                      cover_mime=book.cover_mime, sample_rate=sample_rate)
            written = [m4b_path]
        else:
            written = []
            for index, chapter in enumerate(rendered, start=1):
                mp3_path = folder / f"{index:02d} {_slug(chapter.title)}.mp3"
                encode_mp3(chapter.wav_path, str(mp3_path), title=chapter.title,
                           book_title=book.title, author=book.author,
                           track=index, total=len(rendered),
                           sample_rate=sample_rate)
                written.append(mp3_path)

        write_manifest(
            folder, title=book.title, author=book.author, language=book.language,
            kind="single" if single_file else "chapters",
            chapters=[{"title": item.title, "seconds": round(item.duration_seconds, 2)}
                      for item in rendered],
            total_seconds=sum(item.duration_seconds for item in rendered), genre=book.genre)

        return [folder, *written]

#: Rough spoken length, for showing "about 12 minutes" beside a chapter before
#: anything has been synthesised. Five characters per word is the usual English
#: and Slovak average; 173 wpm is this app's own measured pace at normal speed.
CHARACTERS_PER_WORD = 5.0
WORDS_PER_MINUTE = 173.0


def estimated_seconds(characters: int) -> float:
    return characters / CHARACTERS_PER_WORD / WORDS_PER_MINUTE * 60.0


def _describe(book: Book) -> dict:
    return {
        "title": book.title,
        "author": book.author,
        "chapters": len(book.chapters),
        "chapter_list": [
            {"index": index, "title": chapter.title,
             "characters": len(chapter.text),
             "estimated_seconds": round(estimated_seconds(len(chapter.text)), 1)}
            for index, chapter in enumerate(book.chapters)
        ],
        "characters": book.total_characters,
        "language": book.language,
        "scanned": book.was_scanned,
        "has_cover": book.cover is not None,
    }


def _unique_folder(parent: Path, name: str) -> Path:
    """Never overwrite an audiobook that is already there."""
    candidate = parent / name
    if not candidate.exists():
        return candidate
    for suffix in range(2, 100):
        candidate = parent / f"{name} ({suffix})"
        if not candidate.exists():
            return candidate
    return parent / name


def _slug(value: str) -> str:
    import re

    value = re.sub(r"[^\w\s-]", "", value, flags=re.UNICODE).strip()
    return re.sub(r"\s+", " ", value)[:60] or "Audiobook"


def _remove_tree(path: Path) -> None:
    import shutil

    shutil.rmtree(path, ignore_errors=True)


def main() -> int:
    voice_dir = Path(os.environ.get("AUDIOBOOKIFY_VOICE_DIR", VOICE_DIR))
    return Sidecar(voice_dir=voice_dir).run()


if __name__ == "__main__":
    sys.exit(main())
