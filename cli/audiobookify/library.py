"""The finished audiobooks, as a list the app can show.

Every audiobook is one folder. Chapters live inside it as numbered MP3s; a
single-file audiobook is one M4B inside a folder of its own. Keeping both
shapes identical means the library is just "the folders in here", and the
reader gets one tidy item per book either way.

Each folder carries an `audiobook.json` written at the end of a conversion, so
listing the library never has to open an audio file. A book whose manifest is
missing or damaged is still listed — read from the files on disk — because
disappearing from the library is a far worse failure than showing slightly less
detail.
"""

from __future__ import annotations

import json
import re
import uuid
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path

LIBRARY_DIR = Path.home() / "Music" / "Audiobookify"

MANIFEST_NAME = "audiobook.json"
AUDIO_SUFFIXES = (".mp3", ".m4b", ".m4a")


@dataclass(frozen=True)
class LibraryEntry:
    title: str
    author: str
    folder: Path
    kind: str                       # "chapters" or "single"
    chapter_count: int
    total_seconds: float
    created: str
    audio_files: list[str] = field(default_factory=list)
    #: One entry per audio file, in playing order: the title the reader sees,
    #: how long it runs, and the file it actually is. Paired here rather than in
    #: the app so there is one answer to "which file is chapter 2".
    chapters: list[dict] = field(default_factory=list)
    #: Given once, when the book is made, and never reused -- unlike the folder
    #: name, which the next book of the same title may take. It is what the app
    #: keys favourites and listened-to marks on. Empty for a book made before
    #: ids existed.
    id: str = ""

    def as_dict(self) -> dict:
        return {
            "id": self.id,
            "title": self.title,
            "author": self.author,
            "folder": str(self.folder),
            "kind": self.kind,
            "chapter_count": self.chapter_count,
            "total_seconds": round(self.total_seconds, 2),
            "created": self.created,
            "audio_files": list(self.audio_files),
            "chapters": [dict(chapter) for chapter in self.chapters],
        }


def write_manifest(folder: Path, *, title: str, author: str, language: str,
                   kind: str, chapters: list[dict], total_seconds: float,
                   genre: str | None = None, book_id: str | None = None) -> Path:
    """Record what this folder is, so listing it later costs nothing."""
    path = folder / MANIFEST_NAME
    shelf = {"genre": genre} if genre else {}
    path.write_text(json.dumps({
        "version": 1,
        "id": book_id or uuid.uuid4().hex,
        "title": title,
        "author": author,
        "language": language,
        "kind": kind,
        "chapters": chapters,
        "total_seconds": round(total_seconds, 2),
        "created": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        **shelf,
    }, ensure_ascii=False, indent=2), encoding="utf-8")
    return path


def list_library(directory: Path = LIBRARY_DIR) -> list[LibraryEntry]:
    """Every finished audiobook, newest first."""
    if not directory.is_dir():
        return []

    entries = [
        entry for folder in sorted(directory.iterdir())
        # A leading dot means either a system file or a conversion still being
        # written; neither is a finished book.
        if folder.is_dir() and not folder.name.startswith(".")
        for entry in [read_entry(folder)] if entry is not None
    ]
    # `created` is the primary key because it is when the book was actually
    # made. Modification time breaks ties: several books finished inside the
    # same second would otherwise come back in an arbitrary order.
    return sorted(entries, key=lambda entry: (entry.created, _mtime_of(entry.folder)),
                  reverse=True)


def read_entry(folder: Path) -> LibraryEntry | None:
    """Describe one folder, or None if it holds no audio."""
    audio = sorted((path.name for path in folder.iterdir()
                    if path.is_file() and path.suffix.lower() in AUDIO_SUFFIXES),
                   key=chapter_order)
    if not audio:
        return None

    manifest = _read_manifest(folder)
    created = manifest.get("created") or _timestamp_of(folder)

    return LibraryEntry(
        title=manifest.get("title") or folder.name,
        author=manifest.get("author") or "Unknown",
        folder=folder,
        kind=manifest.get("kind") or _infer_kind(audio),
        chapter_count=manifest.get("chapter_count") or len(audio),
        total_seconds=float(manifest.get("total_seconds") or 0.0),
        created=created,
        audio_files=audio,
        chapters=_chapters(audio, manifest.get("chapters") or []),
        id=str(manifest.get("id") or ""),
    )


def chapter_order(name: str) -> tuple[bool, int, str]:
    """Numbered chapter files by their number, then the rest by name: `100`
    comes after `99`, where by name it would come before `11`."""
    number = re.match(r"\d+", name)
    return (number is None, int(number.group()) if number else 0, name)


def _chapters(audio: list[str], described: list[dict]) -> list[dict]:
    """Pair each audio file with the title and length the manifest recorded.

    The files on disk are the truth: they are what can actually be shared. A
    manifest that lists a different number of chapters is stale — a half-written
    conversion, or a file since deleted — and trusting it would offer the reader
    a chapter that no longer exists. In that case the filenames are used, which
    are a poorer title and a perfectly good one.
    """
    titles = ([str(chapter.get("title") or "") for chapter in described]
              if len(described) == len(audio) else [])
    seconds = ([float(chapter.get("seconds") or 0.0) for chapter in described]
               if len(described) == len(audio) else [])

    return [
        {
            "title": (titles[index] if index < len(titles) and titles[index]
                      else Path(name).stem),
            "seconds": round(seconds[index], 2) if index < len(seconds) else 0.0,
            "file": name,
        }
        for index, name in enumerate(audio)
    ]


def _read_manifest(folder: Path) -> dict:
    path = folder / MANIFEST_NAME
    if not path.is_file():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (ValueError, OSError):
        # A damaged manifest must not hide the book. Fall back to the files.
        return {}
    return data if isinstance(data, dict) else {}


def _infer_kind(audio: list[str]) -> str:
    return "single" if len(audio) == 1 and audio[0].lower().endswith(".m4b") else "chapters"


def _mtime_of(folder: Path) -> float:
    try:
        return folder.stat().st_mtime
    except OSError:
        return 0.0


def _timestamp_of(folder: Path) -> str:
    """When the book appeared, for folders written before manifests existed."""
    newest = max((path.stat().st_mtime for path in folder.iterdir() if path.is_file()),
                 default=folder.stat().st_mtime)
    return datetime.fromtimestamp(newest, timezone.utc).isoformat(timespec="seconds")
