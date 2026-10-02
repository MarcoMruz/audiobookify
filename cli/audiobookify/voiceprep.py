"""Getting a voice onto the disk, and saying which ones are there.

Kept apart from the sidecar so the protocol file only routes.
"""

from __future__ import annotations

import threading
import time
import urllib.error
from pathlib import Path
from typing import Callable

from .errors import VoiceMissingError
from .kokoro import install_kokoro, is_kokoro_installed
from .omni import install_omni, is_omni_installed
from .voicechoice import KOKORO, OMNIVOICE, engine_for, offered
from .voices import ensure_voice, is_installed, voice_for_language

#: Rounded sizes of what each engine downloads, shown beside the choice.
DOWNLOAD_MB = {OMNIVOICE: 3000, KOKORO: 353}
PIPER_DOWNLOAD_MB = 63

BytesFn = Callable[[int, int | None], None]


#: Two books may ask for the same first-time download at once; one fetches it.
_INSTALL_LOCK = threading.Lock()


def throttled(callback: BytesFn, interval: float, clock=time.monotonic) -> BytesFn:
    """Pass on at most one progress report per interval, and always the last."""
    last: list[float | None] = [None]

    def report(done: int, total: int | None) -> None:
        now = clock()
        if last[0] is not None and now - last[0] < interval and done != total:
            return
        last[0] = now
        callback(done, total)

    return report


def voice_installed(choice: str, language: str, voice_dir: Path) -> bool:
    engine = engine_for(choice, language)
    if engine == OMNIVOICE:
        return is_omni_installed(voice_dir)
    if engine == KOKORO:
        return is_kokoro_installed(voice_dir)
    return is_installed(voice_for_language(language), voice_dir)


def ensure_engine(choice: str, language: str, voice_dir: Path, allow_download: bool,
                  on_bytes: BytesFn | None = None) -> None:
    """Make the voice's files present, or say plainly that they are not."""
    if voice_installed(choice, language, voice_dir):
        return
    if not allow_download:
        raise VoiceMissingError()
    with _INSTALL_LOCK:
        if voice_installed(choice, language, voice_dir):
            return
        engine = engine_for(choice, language)
        try:
            if engine == OMNIVOICE:
                install_omni(voice_dir, on_bytes)
            elif engine == KOKORO:
                install_kokoro(voice_dir, on_bytes)
            else:
                ensure_voice(voice_for_language(language), voice_dir, on_bytes=on_bytes)
        # Offline, out of disk or a bad listing: the same plain message Piper gives.
        except (urllib.error.URLError, OSError, ValueError) as exc:
            raise VoiceMissingError() from exc


def voices_status(voice_dir: Path, languages=("sk", "en")) -> dict[str, list[dict]]:
    return {
        language: [{"voice": choice,
                    "installed": voice_installed(choice, language, voice_dir),
                    "download_mb": DOWNLOAD_MB.get(engine_for(choice, language),
                                                   PIPER_DOWNLOAD_MB)}
                   for choice in offered(language)]
        for language in languages
    }
