"""Voice files: fetch them ahead of time, then never need the network again.

The app's promise is that converting a book works offline. That only holds if
the voice is already on disk, so downloading is a separate, explicit step that
happens when the app opens and has a connection — never in the middle of a
conversion.

Update checking is deliberately best-effort: being offline is a normal state,
not an error, and it must never stop somebody converting a book.
"""

from __future__ import annotations

import json
import shutil
import urllib.error
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Callable
from urllib.request import urlopen

from .errors import VoiceMissingError

#: Where voice files live. One documented directory, outside the code, so the
#: app bundle stays read-only and voices survive an app update.
VOICE_DIR = Path.home() / "Library" / "Application Support" / "Audiobookify" / "voices"

#: The catalogue Piper publishes for its voice repository.
CATALOGUE_URL = "https://huggingface.co/rhasspy/piper-voices/resolve/main/voices.json"

NETWORK_TIMEOUT_SECONDS = 20

#: Slovak has exactly one Piper voice. English has many; `lessac` is the
#: reference voice the Slovak voice was finetuned from, which keeps the two
#: sounding like relatives rather than strangers.
VOICE_FOR_LANGUAGE: dict[str, str] = {
    "sk": "sk_SK-lili-medium",
    "en": "en_US-lessac-medium",
}
FALLBACK_LANGUAGE = "en"

ProgressFn = Callable[[str], None]
#: (bytes downloaded, total bytes or None when the server does not say)
DownloadProgressFn = Callable[[int, "int | None"], None]

#: Read size. Large enough not to thrash on a fast connection, small enough
#: that the progress bar still moves several times a second on a slow one.
CHUNK_BYTES = 256 * 1024


@dataclass(frozen=True)
class Voice:
    """A voice as it exists on this machine."""

    name: str
    model_path: Path
    config_path: Path

    @property
    def is_installed(self) -> bool:
        return self.model_path.is_file() and self.config_path.is_file()


@dataclass(frozen=True)
class UpdateStatus:
    """What `check_for_updates` found. Never raises; being offline is normal."""

    checked: bool
    offline: bool
    outdated: tuple[str, ...] = ()
    missing: tuple[str, ...] = ()

    @property
    def has_work(self) -> bool:
        return bool(self.outdated or self.missing)


def voice_for_language(language: str) -> str:
    return VOICE_FOR_LANGUAGE.get(language, VOICE_FOR_LANGUAGE[FALLBACK_LANGUAGE])


def describe(name: str, directory: Path = VOICE_DIR) -> Voice:
    """Where a voice's files would live, whether or not they are there yet."""
    return Voice(
        name=name,
        model_path=directory / f"{name}.onnx",
        config_path=directory / f"{name}.onnx.json",
    )


def list_installed(directory: Path = VOICE_DIR) -> list[str]:
    """Voices usable right now, with no network. Cheap enough to call on launch."""
    if not directory.is_dir():
        return []
    return sorted(
        path.name[: -len(".onnx")]
        for path in directory.glob("*.onnx")
        if describe(path.name[: -len(".onnx")], directory).is_installed
    )


def is_installed(name: str, directory: Path = VOICE_DIR) -> bool:
    return describe(name, directory).is_installed


def ensure_voice(name: str, directory: Path = VOICE_DIR,
                 on_progress: ProgressFn | None = None,
                 allow_download: bool = True,
                 on_bytes: DownloadProgressFn | None = None) -> Voice:
    """Return a ready-to-use voice, downloading it only if it is missing.

    Set `allow_download=False` to assert the offline path: it will raise rather
    than quietly reaching for the network.
    """
    voice = describe(name, directory)
    if voice.is_installed:
        return voice

    if not allow_download:
        raise VoiceMissingError()

    if on_progress:
        on_progress(f"Getting the {name} voice ready")
    download_voice(name, directory, on_progress=on_bytes)

    voice = describe(name, directory)
    if not voice.is_installed:
        raise VoiceMissingError()
    return voice


def voice_urls(name: str) -> list[tuple[str, str]]:
    """Return [(filename, url)] for a voice, model first.

    Piper's own `download_voice` has no progress callback, so the download is
    done here instead — but the URL layout is still Piper's, taken from its
    module rather than copied, so a change upstream shows up as an error
    instead of a silent 404.
    """
    from piper.download_voices import URL_FORMAT, VOICE_PATTERN

    match = VOICE_PATTERN.match(name)
    if not match:
        raise VoiceMissingError()

    parts = match.groupdict()
    lang_code = f"{parts['lang_family']}_{parts['lang_region']}"

    # The model comes first deliberately: it is over 99% of the bytes, so it is
    # what the progress bar should track. Fetching the tiny config first would
    # leave the bar at nothing and then jump.
    return [
        (f"{name}{extension}",
         URL_FORMAT.format(lang_family=parts["lang_family"], lang_code=lang_code,
                           voice_name=parts["voice_name"],
                           voice_quality=parts["voice_quality"],
                           extension=extension))
        for extension in (".onnx", ".onnx.json")
    ]


def download_voice(name: str, directory: Path = VOICE_DIR,
                   on_progress: DownloadProgressFn | None = None) -> Voice:
    """Fetch one voice, reporting bytes as they arrive.

    Written to a `.part` file and renamed only on success, so an interrupted
    download can never be mistaken for an installed voice.
    """
    directory.mkdir(parents=True, exist_ok=True)
    targets = voice_urls(name)

    try:
        for index, (filename, url) in enumerate(targets):
            # Only the model reports progress. It is over 99% of the bytes, and
            # reporting the tiny config separately would send the bar back to
            # zero for a final fraction of a second -- which reads as a restart.
            _download_file(url, directory / filename,
                           on_progress if index == 0 else None)
    except (urllib.error.URLError, OSError, ValueError) as exc:
        _remove_partial(name, directory)
        raise VoiceMissingError() from exc

    voice = describe(name, directory)
    if not voice.is_installed:
        _remove_partial(name, directory)
        raise VoiceMissingError()
    return voice


def _download_file(url: str, target: Path,
                   on_progress: DownloadProgressFn | None) -> None:
    partial = target.with_suffix(target.suffix + ".part")
    downloaded = 0

    with urlopen(url, timeout=NETWORK_TIMEOUT_SECONDS) as response:
        header = response.headers.get("Content-Length")
        total = int(header) if header else None

        with open(partial, "wb") as handle:
            while True:
                chunk = response.read(CHUNK_BYTES)
                if not chunk:
                    break
                handle.write(chunk)
                downloaded += len(chunk)
                if on_progress:
                    on_progress(downloaded, total)

    # A server that reported a length and then sent less means a truncated file.
    if total is not None and downloaded != total:
        partial.unlink(missing_ok=True)
        raise OSError(f"expected {total} bytes, received {downloaded}")

    partial.replace(target)
    if on_progress and total is not None:
        on_progress(total, total)


def check_for_updates(directory: Path = VOICE_DIR,
                      wanted: tuple[str, ...] | None = None) -> UpdateStatus:
    """Compare what is on disk against the published catalogue.

    Reports only; it never downloads. Being offline yields `offline=True` rather
    than an exception, because a user with no connection must still be able to
    convert a book with the voice they already have.
    """
    names = wanted if wanted is not None else tuple(VOICE_FOR_LANGUAGE.values())
    missing = tuple(name for name in names if not is_installed(name, directory))

    catalogue = _fetch_catalogue()
    if catalogue is None:
        return UpdateStatus(checked=False, offline=True, missing=missing)

    outdated = tuple(
        name for name in names
        if is_installed(name, directory) and _is_stale(name, catalogue, directory)
    )
    return UpdateStatus(checked=True, offline=False, outdated=outdated, missing=missing)


def _fetch_catalogue() -> dict | None:
    try:
        with urllib.request.urlopen(CATALOGUE_URL, timeout=NETWORK_TIMEOUT_SECONDS) as response:
            return json.loads(response.read().decode("utf-8"))
    except (urllib.error.URLError, OSError, ValueError, TimeoutError):
        return None


def _is_stale(name: str, catalogue: dict, directory: Path) -> bool:
    """A voice is stale when the published model file size differs from ours.

    The catalogue carries a size and an md5 per file. Size is enough to notice a
    republished voice and costs nothing to compare; hashing every model on every
    launch would be wasteful for a check that only ever suggests an action.
    """
    entry = catalogue.get(name)
    if not isinstance(entry, dict):
        return False

    for relative_path, details in (entry.get("files") or {}).items():
        if not relative_path.endswith(".onnx"):
            continue
        expected = (details or {}).get("size_bytes")
        local = directory / f"{name}.onnx"
        if expected and local.is_file() and local.stat().st_size != expected:
            return True
    return False


def _remove_partial(name: str, directory: Path) -> None:
    """A half-written voice is worse than no voice; it would fail at synthesis."""
    for path in (directory / f"{name}.onnx", directory / f"{name}.onnx.json"):
        if path.exists():
            path.unlink(missing_ok=True)
    for partial in directory.glob(f"{name}*.part"):
        partial.unlink(missing_ok=True)
    staging = directory / name
    if staging.is_dir():
        shutil.rmtree(staging, ignore_errors=True)
