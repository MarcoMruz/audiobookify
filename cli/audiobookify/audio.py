"""Everything that touches ffmpeg or a wave file."""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import wave
import zipfile
from dataclasses import dataclass

import numpy as np

#: EBU R128 target. -18 LUFS sits inside the ACX audiobook window (-23 to -18)
#: and is comfortable on a phone speaker without clipping on peaks.
LOUDNESS_TARGET_LUFS = -18.0
TRUE_PEAK_CEILING_DB = -3.0
LOUDNESS_RANGE = 11.0

BITRATE = "64k"


class FfmpegError(RuntimeError):
    pass


@dataclass
class ChapterAudio:
    title: str
    wav_path: str
    duration_seconds: float


def ffmpeg_path() -> str:
    found = shutil.which("ffmpeg")
    if not found:
        raise FfmpegError("ffmpeg was not found on PATH")
    return found


def ffprobe_path() -> str:
    found = shutil.which("ffprobe")
    if not found:
        raise FfmpegError("ffprobe was not found on PATH")
    return found


def write_wav(path: str, samples: np.ndarray, sample_rate: int) -> float:
    """Write float samples in [-1, 1] as 16-bit mono PCM. Returns duration."""
    samples = np.asarray(samples, dtype=np.float32).reshape(-1)
    peak = float(np.max(np.abs(samples))) if samples.size else 0.0
    if peak > 1.0:
        samples = samples / peak
    pcm = (samples * 32767.0).astype(np.int16)

    with wave.open(path, "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(sample_rate)
        handle.writeframes(pcm.tobytes())

    return len(pcm) / float(sample_rate)


def _run(args: list[str]) -> str:
    result = subprocess.run(args, capture_output=True, text=True)
    if result.returncode != 0:
        raise FfmpegError(result.stderr.strip()[-2000:])
    return result.stdout


def _loudnorm(sample_rate: int) -> str:
    """Loudness filter, followed by a resample back to the source rate.

    ffmpeg's `loudnorm` runs its analysis at 192 kHz internally and leaves the
    stream there, so without an explicit resample the encoder inherits a wildly
    upsampled rate (48 kHz for MP3, 96 kHz for AAC were both observed). That is
    pure waste in a 64 kbps mono voice file, and 96 kHz AAC is not a safe bet
    for Apple Books playback.
    """
    return (
        f"loudnorm=I={LOUDNESS_TARGET_LUFS}:TP={TRUE_PEAK_CEILING_DB}"
        f":LRA={LOUDNESS_RANGE},aresample={sample_rate}"
    )


def encode_mp3(wav_path: str, mp3_path: str, *, title: str, book_title: str,
               author: str, track: int, total: int, sample_rate: int) -> None:
    """Loudness-normalise and encode one chapter as mono 64 kbps MP3."""
    _run([
        ffmpeg_path(), "-y", "-loglevel", "error",
        "-i", wav_path,
        "-af", _loudnorm(sample_rate),
        "-ac", "1", "-ar", str(sample_rate),
        "-c:a", "libmp3lame", "-b:a", BITRATE,
        "-metadata", f"title={title}",
        "-metadata", f"album={book_title}",
        "-metadata", f"artist={author}",
        "-metadata", f"track={track}/{total}",
        "-metadata", "genre=Audiobook",
        mp3_path,
    ])


def zip_files(paths: list[str], zip_path: str) -> None:
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as archive:
        for path in paths:
            archive.write(path, arcname=os.path.basename(path))


def build_m4b(chapters: list[ChapterAudio], m4b_path: str, *, book_title: str,
              author: str, cover: bytes | None, cover_mime: str | None,
              sample_rate: int) -> None:
    """Join every chapter into one M4B carrying chapter markers and metadata."""
    with tempfile.TemporaryDirectory() as work:
        concat_list = os.path.join(work, "chapters.txt")
        with open(concat_list, "w", encoding="utf-8") as handle:
            for chapter in chapters:
                # Absolute, always. ffmpeg's concat demuxer resolves relative
                # entries against the LIST FILE's directory -- a temp dir here --
                # not the working directory, so a relative chapter path silently
                # becomes an unopenable one.
                absolute = os.path.abspath(chapter.wav_path)
                escaped = absolute.replace("'", r"'\''")
                handle.write(f"file '{escaped}'\n")

        metadata_path = os.path.join(work, "metadata.txt")
        _write_ffmetadata(metadata_path, chapters, book_title=book_title, author=author)

        args = [
            ffmpeg_path(), "-y", "-loglevel", "error",
            "-f", "concat", "-safe", "0", "-i", concat_list,
            "-i", metadata_path,
        ]

        cover_path = _write_cover(work, cover, cover_mime)
        if cover_path:
            args += ["-i", cover_path]

        args += [
            "-map", "0:a",
            "-map_metadata", "1",
            "-map_chapters", "1",
            "-af", _loudnorm(sample_rate),
            "-ac", "1", "-ar", str(sample_rate),
            "-c:a", "aac", "-b:a", BITRATE,
        ]
        if cover_path:
            args += [
                "-map", "2:v", "-c:v", "copy",
                "-disposition:v:0", "attached_pic",
            ]
        args += ["-f", "mp4", m4b_path]

        _run(args)


def _write_ffmetadata(path: str, chapters: list[ChapterAudio], *, book_title: str,
                      author: str) -> None:
    lines = [
        ";FFMETADATA1",
        f"title={_escape(book_title)}",
        f"artist={_escape(author)}",
        f"album={_escape(book_title)}",
        "genre=Audiobook",
    ]
    start_ms = 0
    for chapter in chapters:
        end_ms = start_ms + int(round(chapter.duration_seconds * 1000))
        lines += [
            "[CHAPTER]",
            "TIMEBASE=1/1000",
            f"START={start_ms}",
            f"END={end_ms}",
            f"title={_escape(chapter.title)}",
        ]
        start_ms = end_ms

    with open(path, "w", encoding="utf-8") as handle:
        handle.write("\n".join(lines) + "\n")


def _write_cover(work: str, cover: bytes | None, cover_mime: str | None) -> str | None:
    if not cover:
        return None
    suffix = ".png" if (cover_mime or "").endswith("png") else ".jpg"
    path = os.path.join(work, f"cover{suffix}")
    with open(path, "wb") as handle:
        handle.write(cover)
    return path


def _escape(value: str) -> str:
    """ffmetadata treats = ; # \\ and newline as special."""
    for character in ("\\", "=", ";", "#", "\n"):
        value = value.replace(character, "\\" + character)
    return value
