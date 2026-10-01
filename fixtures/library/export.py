"""Record how the Mac lists library folders, for the Swift kit.

Run from cli/:  .venv/bin/python ../fixtures/library/export.py
"""
from __future__ import annotations

import json
import shutil
from pathlib import Path

from audiobookify.library import list_library, read_entry

HERE = Path(__file__).resolve().parent
CASES = HERE / "cases"

MANIFEST = {"version": 1, "id": "66bd1f71168c42228e69bcd83c259edc", "title": "Povesti",
            "author": "Pavol Dobšinský", "language": "sk", "kind": "chapters",
            "chapters": [{"title": "Úvod", "seconds": 12.35}, {"title": "Soľ nad zlato", "seconds": 600.0}],
            "total_seconds": 612.35, "created": "2026-09-29T07:13:10+00:00"}

LAYOUT: dict[str, dict[str, object]] = {
    "with-manifest": {"01 Úvod.m4a": b"", "02 Soľ nad zlato.m4a": b"", "audiobook.json": MANIFEST},
    "single": {"Povesti.m4b": b"", "audiobook.json": {**MANIFEST, "kind": "single", "id": "0" * 32,
                                                       "created": "2026-09-28T07:00:00+00:00",
                                                       "chapters": [{"title": "Povesti", "seconds": 612.35}]}},
    "no-manifest": {"01 Prvá.mp3": b"", "02 Druhá.mp3": b""},
    "damaged-manifest": {"01 A.m4a": b"", "audiobook.json": b"{not json"},
    "manifest-not-a-dict": {"01 A.m4a": b"", "audiobook.json": [1, 2]},
    # Its own date: equal dates fall back to file times, which git does not keep.
    "stale-manifest": {"01 A.m4a": b"", "02 B.m4a": b"", "03 C.m4a": b"",
                       "audiobook.json": {**MANIFEST, "created": "2026-09-26T07:00:00+00:00"}},
    "no-id": {"01 A.m4a": b"", "audiobook.json": {k: v for k, v in MANIFEST.items() if k != "id"}
              | {"chapters": [{"title": "", "seconds": 1.004}], "created": "2026-09-27T07:00:00+00:00"}},
    "upper-case-suffix": {"01 A.MP3": b"", "cover.jpg": b""},
    "sort-order": {"Ábel.m4a": b"", "B.m4a": b"", "a.m4a": b"", "Z.m4a": b""},
    # By name, `100` sorts before `11`; chapters go by their number.
    "past-ninety-nine": {"09 I.m4a": b"", "10 J.m4a": b"", "11 K.m4a": b"", "100 L.m4a": b"",
                         "audiobook.json": {**MANIFEST, "id": "1" * 32, "created": "2026-09-25T07:00:00+00:00",
                                            "chapters": [{"title": t, "seconds": 1.0} for t in "IJKL"]}},
    "no-audio": {"cover.jpg": b"", "notes.txt": b""},
    ".Povesti-job1-working": {"01 A.m4a": b""},
}


def write_case(folder: Path, files: dict[str, object]) -> None:
    folder.mkdir(parents=True)
    for name, content in files.items():
        data = content if isinstance(content, bytes) else json.dumps(content, ensure_ascii=False).encode()
        (folder / name).write_bytes(data)


def describe(entry, files: dict[str, object]) -> dict | None:
    if entry is None:
        return None
    d = entry.as_dict()
    d["folder"] = Path(d["folder"]).name
    # Without `created` in a manifest it comes from file times, which git does not keep.
    manifest = files.get("audiobook.json")
    if not (isinstance(manifest, dict) and "created" in manifest):
        d["created"] = None
    return d


def main() -> None:
    shutil.rmtree(CASES, ignore_errors=True)
    for name, files in LAYOUT.items():
        write_case(CASES / name, files)
    expected = {
        "entries": {name: describe(read_entry(CASES / name), files) for name, files in LAYOUT.items()},
        "listed": [e.folder.name for e in list_library(CASES)
                   if describe(e, LAYOUT[e.folder.name])["created"]],
    }
    (HERE / "expected.json").write_text(json.dumps(expected, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
