"""Kokoro: the Natural English voice on the Mac, on the CPU."""

from __future__ import annotations

from pathlib import Path
from typing import Callable

import numpy as np

from .errors import VoiceMissingError
from .synth import resolve_espeak_data_dir
from .voicechoice import kokoro_speed
from .voices import _download_file

RELEASE = "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/"
#: fp32, not int8: int8 measured 0.42 against fp32's 0.19 on an M5 CPU (2026-10-02).
KOKORO_FILES = {name: RELEASE + name for name in ("kokoro-v1.0.onnx", "voices-v1.0.bin")}
#: Bytes of the pinned release files (measured 2026-10-02), so progress knows its total up front.
KOKORO_SIZES = {"kokoro-v1.0.onnx": 325532387, "voices-v1.0.bin": 28214398}
VOICE = "af_heart"
THREADS = 4


def kokoro_dir(voice_dir: Path) -> Path:
    return Path(voice_dir) / "kokoro"


def is_kokoro_installed(voice_dir: Path) -> bool:
    return all((kokoro_dir(voice_dir) / name).exists() for name in KOKORO_FILES)


def install_kokoro(voice_dir: Path, on_bytes: Callable[[int, int], None] | None = None,
                   download=_download_file) -> Path:
    target = kokoro_dir(voice_dir)
    target.mkdir(parents=True, exist_ok=True)  # _download_file does not create folders
    missing = [name for name in KOKORO_FILES if not (target / name).exists()]
    total = sum(KOKORO_SIZES[name] for name in missing)
    offset = 0
    for name in missing:
        def report(done: int, _file_total: int | None, offset=offset) -> None:
            if on_bytes:
                on_bytes(offset + done, total)

        download(KOKORO_FILES[name], target / name, report)
        offset += KOKORO_SIZES[name]
        if on_bytes:
            on_bytes(offset, total)
    return target


def _load(directory: Path):
    import onnxruntime as ort
    from kokoro_onnx import EspeakConfig, Kokoro

    options = ort.SessionOptions()
    options.intra_op_num_threads = THREADS
    session = ort.InferenceSession(str(directory / "kokoro-v1.0.onnx"), options,
                                   providers=["CPUExecutionProvider"])
    # The espeakng_loader wheel lacks phontab; use the data the converter already resolves.
    data = resolve_espeak_data_dir()
    config = EspeakConfig(data_path=str(data)) if data else None
    return Kokoro.from_session(session, str(directory / "voices-v1.0.bin"), espeak_config=config)


class KokoroSpeaker:
    def __init__(self, voice_dir: Path, load=_load) -> None:
        if not is_kokoro_installed(voice_dir):
            raise VoiceMissingError()
        self.name = "kokoro-en"
        self.sample_rate = 24000
        self._kokoro = load(kokoro_dir(voice_dir))

    def say_preset(self, text: str, preset: str) -> np.ndarray:
        audio, _rate = self._kokoro.create(text, voice=VOICE, speed=kokoro_speed(preset), lang="en-us")
        return np.asarray(audio, dtype=np.float32).reshape(-1)
