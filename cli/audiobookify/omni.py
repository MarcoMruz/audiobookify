"""The OmniVoice voice, run on the Mac's GPU.

Loaded only for books that use it, so Quick never pays for torch's import.
"""

from __future__ import annotations

import json
import threading
import urllib.request
from pathlib import Path
from typing import Callable

import numpy as np

from .errors import VoiceMissingError
from .voicechoice import omni_speed, resolve_steps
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
        done = before + size
        # A retry after a cut 3 GB download keeps the files it already has.
        if destination.is_file() and destination.stat().st_size == size:
            continue
        # _download_file does not create folders, and weights live in subfolders.
        destination.parent.mkdir(parents=True, exist_ok=True)
        try:
            download(url, destination, report)
        except BaseException:
            Path(str(destination) + ".part").unlink(missing_ok=True)
            raise
    (target / COMPLETE_MARK).write_text(OMNI_REVISION)
    return target


#: One fixed sentence per language makes the narrator; every book clones it.
REFERENCE_TEXT = {
    "sk": "Keď sa ráno zobudil, slnko už svietilo cez okno a vonku bolo počuť vtáky.",
    "en": "When he woke up in the morning, the sun was already shining through the window.",
}
DESIGN = {
    "sk": "female, middle-aged, low pitch",
    "en": "female, middle-aged, low pitch, american accent",
}
#: The narrator is designed at full quality once; books may use fewer steps.
DESIGN_STEPS = 32
SEED = 7


def _load_model(directory: Path):
    import torch
    from omnivoice import OmniVoice

    if torch.backends.mps.is_available():
        return OmniVoice.from_pretrained(str(directory), device_map="mps", dtype=torch.float16)
    return OmniVoice.from_pretrained(str(directory), device_map="cpu", dtype=torch.float32)


#: One 3 GB model per process, however many books and languages use it.
_LOCK = threading.Lock()
_MODELS: dict[str, object] = {}
_PROMPTS: dict[tuple[str, str], object] = {}


def _reset_shared() -> None:
    with _LOCK:
        _MODELS.clear()
        _PROMPTS.clear()


def _shared(directory: Path, language: str, load_model):
    """The loaded model and this language's narrator, each made once."""
    key = str(directory)
    with _LOCK:
        if key not in _MODELS:
            _MODELS[key] = load_model(directory)
        model = _MODELS[key]
        if (key, language) not in _PROMPTS:
            rate = int(model.sampling_rate)
            reference = _reference(model, directory, language, rate)
            _PROMPTS[(key, language)] = model.create_voice_clone_prompt(
                ref_audio=(reference, rate), ref_text=REFERENCE_TEXT[language])
        return model, _PROMPTS[(key, language)]


def _reference(model, directory: Path, language: str, rate: int):
    import soundfile as sf

    path = directory / f"reference-{language}.wav"
    if path.exists():
        audio, _rate = sf.read(str(path), dtype="float32")
        return _as_tensor(audio)
    _seed(SEED)
    audio = model.generate(text=REFERENCE_TEXT[language], language=language,
                           instruct=DESIGN[language], num_step=DESIGN_STEPS)[0]
    sf.write(str(path), _flat(audio), rate)
    return _as_tensor(audio)


class OmniSpeaker:
    """A language and a step count, viewed onto the one shared model."""

    def __init__(self, language: str, voice_dir: Path, steps: int, load_model=_load_model) -> None:
        if not is_omni_installed(voice_dir):
            raise VoiceMissingError()
        self.language = language if language in REFERENCE_TEXT else "en"
        self.name = f"natural-{self.language}"
        self.steps = resolve_steps(steps)
        self._model, self._prompt = _shared(omni_dir(voice_dir), self.language, load_model)
        self.sample_rate = int(self._model.sampling_rate)

    def say(self, text: str, speed_preset: str) -> np.ndarray:
        audio = self._model.generate(text=text, language=self.language,
                                     voice_clone_prompt=self._prompt, num_step=self.steps,
                                     speed=omni_speed(speed_preset), pad_duration=0.0)[0]
        return _flat(audio)

    def say_preset(self, text: str, preset: str) -> np.ndarray:
        return self.say(text, preset)


def _flat(audio) -> np.ndarray:
    if hasattr(audio, "detach"):  # a torch tensor
        audio = audio.detach().cpu().numpy()
    return np.asarray(audio, dtype=np.float32).reshape(-1)


def _as_tensor(audio):
    flat = _flat(audio)
    try:
        import torch
        return torch.tensor(flat).unsqueeze(0)
    except ImportError:  # unit tests run without torch
        return flat[None, :]


def _seed(seed: int) -> None:
    try:
        import torch
        torch.manual_seed(seed)
    except ImportError:
        pass
