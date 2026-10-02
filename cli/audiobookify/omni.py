"""The OmniVoice voice, run on the Mac's GPU.

Loaded only for books that use it, so Quick never pays for torch's import.
"""

from __future__ import annotations

import json
import urllib.request
from pathlib import Path
from typing import Callable

from .voices import _download_file

OMNI_REPO = "k2-fsa/OmniVoice"
#: Pinned: the reference voice is designed from these weights, and a newer
#: snapshot could change how every later chunk sounds.
OMNI_REVISION = "c5fdb5ccb189668d56333f77ba2629f4cd7535f4"
#: Written last, so a folder without it was never finished.
COMPLETE_MARK = ".complete"


def omni_dir(voice_dir: Path) -> Path:
    return Path(voice_dir) / "omnivoice"


def is_omni_installed(voice_dir: Path) -> bool:
    return (omni_dir(voice_dir) / COMPLETE_MARK).exists()


def _list_files() -> list[tuple[str, int]]:
    url = f"https://huggingface.co/api/models/{OMNI_REPO}/tree/{OMNI_REVISION}?recursive=1"
    with urllib.request.urlopen(url, timeout=30) as response:
        entries = json.load(response)
    return [(entry["path"], int(entry.get("size") or 0))
            for entry in entries if entry.get("type") == "file"]


def install_omni(voice_dir: Path, on_bytes: Callable[[int, int], None] | None = None,
                 list_files: Callable[[], list[tuple[str, int]]] = _list_files,
                 download=_download_file) -> Path:
    target = omni_dir(voice_dir)
    if is_omni_installed(voice_dir):
        return target
    files = list_files()
    total = sum(size for _path, size in files)
    done = 0
    for path, size in files:
        url = f"https://huggingface.co/{OMNI_REPO}/resolve/{OMNI_REVISION}/{path}"
        before = done

        def report(file_done: int, _file_total: int | None, before=before) -> None:
            if on_bytes:
                on_bytes(before + file_done, total)

        destination = target / path
        # _download_file does not create folders, and weights live in subfolders.
        destination.parent.mkdir(parents=True, exist_ok=True)
        download(url, destination, report)
        done = before + size
    (target / COMPLETE_MARK).write_text(OMNI_REVISION)
    return target
