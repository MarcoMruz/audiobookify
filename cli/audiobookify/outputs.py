"""Where a finished book lands: one folder per book, named after it."""

from __future__ import annotations

import re
import shutil
from pathlib import Path

from .audio import ChapterAudio, build_m4b, encode_mp3
from .book import Book
from .library import write_manifest


def write_outputs(book: Book, rendered: list[ChapterAudio], output_dir: Path,
                  sample_rate: int, single_file: bool, book_id: str | None = None) -> list[Path]:
    """Every audiobook becomes one folder, whichever shape it is inside.

    Chapters get numbered MP3s; a single-file book gets one M4B. Keeping
    both in a folder of their own means the library is simply "the folders
    in here", and the reader sees one tidy item per book rather than a
    folder for some books and a loose file for others.
    """
    folder = unique_folder(output_dir, slug(book.title))
    folder.mkdir(parents=True, exist_ok=True)

    if single_file:
        m4b_path = folder / f"{slug(book.title)}.m4b"
        build_m4b(rendered, str(m4b_path), book_title=book.title,
                  author=book.author, cover=book.cover,
                  cover_mime=book.cover_mime, sample_rate=sample_rate)
        written = [m4b_path]
    else:
        written = [
            _encode_chapter(book, chapter, folder, index, len(rendered), sample_rate)
            for index, chapter in enumerate(rendered, start=1)
        ]

    write_manifest(
        folder, title=book.title, author=book.author, language=book.language,
        kind="single" if single_file else "chapters",
        chapters=[{"title": item.title, "seconds": round(item.duration_seconds, 2)}
                  for item in rendered],
        total_seconds=sum(item.duration_seconds for item in rendered), genre=book.genre,
        book_id=book_id)

    return [folder, *written]


def _encode_chapter(book: Book, chapter: ChapterAudio, folder: Path, index: int,
                    total: int, sample_rate: int) -> Path:
    mp3_path = folder / f"{index:02d} {slug(chapter.title)}.mp3"
    encode_mp3(chapter.wav_path, str(mp3_path), title=chapter.title,
               book_title=book.title, author=book.author,
               track=index, total=total, sample_rate=sample_rate)
    return mp3_path


def unique_folder(parent: Path, name: str) -> Path:
    """Never overwrite an audiobook that is already there."""
    candidate = parent / name
    if not candidate.exists():
        return candidate
    for suffix in range(2, 100):
        candidate = parent / f"{name} ({suffix})"
        if not candidate.exists():
            return candidate
    return parent / name


def slug(value: str) -> str:
    value = re.sub(r"[^\w\s-]", "", value, flags=re.UNICODE).strip()
    return re.sub(r"\s+", " ", value)[:60] or "Audiobook"


def remove_tree(path: Path) -> None:
    shutil.rmtree(path, ignore_errors=True)
