"""Speech synthesis with Piper, entirely on-device.

Verified against piper-tts 1.7.0. `PiperVoice.load()` takes the .onnx path and
finds its .onnx.json alongside; `synthesize()` returns an iterable of
`AudioChunk`, each carrying `.audio_float_array` and `.sample_rate`. espeak-ng
phoneme data ships inside the wheel, so nothing is fetched at synthesis time.

Piper replaced Kokoro because Kokoro has no Slovak voice; Kokoro is back for
English Natural (kokoro.py).
"""

from __future__ import annotations

import os
import shutil
import threading
import time
from contextlib import contextmanager
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable

import numpy as np

from .book import Book
from .chunking import Chunk, chunk_text
from .language import DEFAULT_LANGUAGE
from .speech import speak
from .voicechoice import KOKORO, OMNIVOICE, engine_for
from .voices import VOICE_DIR, Voice, ensure_voice, voice_for_language

#: Piper's `length_scale` is a duration multiplier: larger is slower. The
#: measured default rate for the Slovak voice was brisk for long-form listening,
#: so "normal" is deliberately a little slower than the model's own default.
SPEED_PRESETS: dict[str, float] = {
    "slower": 1.30,
    "normal": 1.15,
    "faster": 1.00,
}
DEFAULT_SPEED = "normal"

#: How long to stay quiet after a chunk, in seconds.
#:
#: One length for every seam is what makes a synthetic reading sound like a
#: machine working through a list. A person reading aloud rests differently at
#: the end of a paragraph than at the end of a sentence, and barely at all in
#: the middle of one. These four are the shape of that, not a measurement --
#: they are meant to be judged by ear and adjusted here, in one place.
PAUSE_AFTER_TITLE = 0.45
PAUSE_AFTER_PARAGRAPH = 0.55
PAUSE_AFTER_SENTENCE = 0.30
#: A chunk that stops mid-sentence: the thought is unfinished, so this is only
#: enough to keep the two halves from colliding.
PAUSE_MID_SENTENCE = 0.05

#: Kept for anything still asking for a single uniform gap.
PAUSE_BETWEEN_CHUNKS = PAUSE_AFTER_SENTENCE

ProgressFn = Callable[[str, int, int], None]

#: espeak-ng stores its data directory in a fixed-size internal buffer of 160
#: bytes. Hand it a longer path and it does NOT report an error usefully: it
#: silently falls back to the absolute path that was compiled into the library
#: on whatever machine built the wheel, fails to find its phoneme tables there,
#: prints one line to stderr, and then produces no speech at all.
#:
#: This is invisible during development, where the path is short. It appears
#: only once the app is bundled, because
#: "…/Audiobookify.app/Contents/Resources/sidecar/lib/python3.12/site-packages/piper/espeak-ng-data"
#: is comfortably over the limit. Measured: 171 characters failed, 96 worked.
ESPEAK_PATH_LIMIT = 150


def resolve_espeak_data_dir() -> Path | None:
    """Find espeak's data at a path short enough for it to actually read.

    Returns None to mean "let piper use its own default", which is correct when
    that default is already short enough.
    """
    candidates: list[Path] = []

    override = os.environ.get("AUDIOBOOKIFY_ESPEAK_DATA")
    if override:
        candidates.append(Path(override))

    # A shallow copy placed beside the sidecar by the packaging script. This is
    # the whole reason that copy exists.
    for parent in Path(__file__).resolve().parents:
        shallow = parent / "espeak-ng-data"
        if shallow.is_dir():
            candidates.append(shallow)
            break

    try:
        from piper.phonemize_espeak import ESPEAK_DATA_DIR
        candidates.append(Path(ESPEAK_DATA_DIR))
    except ImportError:
        pass

    usable = [c for c in candidates if c.is_dir()]
    for candidate in usable:
        if len(str(candidate)) <= ESPEAK_PATH_LIMIT:
            return candidate

    # Everything we know about is too deep. Mirror it somewhere short once.
    return _mirror_espeak_data(usable[0]) if usable else None


def _mirror_espeak_data(source: Path) -> Path | None:
    """Copy the data somewhere with a short path, so espeak can read it."""
    for base in (VOICE_DIR.parent, Path(os.environ.get("TMPDIR", "/tmp"))):
        target = base / "espeak-ng-data"
        if len(str(target)) > ESPEAK_PATH_LIMIT:
            continue
        try:
            if not (target / "phontab").is_file():
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copytree(source, target, dirs_exist_ok=True)
            return target
        except OSError:
            continue
    return None


@dataclass
class ChapterTiming:
    title: str
    chunk_count: int
    synthesis_seconds: float
    audio_seconds: float

    @property
    def realtime_factor(self) -> float:
        """Seconds of audio produced per second of wall clock. Higher is better."""
        return self.audio_seconds / self.synthesis_seconds if self.synthesis_seconds else 0.0


@dataclass
class SynthesisResult:
    sample_rate: int
    chapters: list[tuple[str, np.ndarray]] = field(default_factory=list)
    timings: list[ChapterTiming] = field(default_factory=list)

    @property
    def total_audio_seconds(self) -> float:
        return sum(timing.audio_seconds for timing in self.timings)

    @property
    def total_synthesis_seconds(self) -> float:
        return sum(timing.synthesis_seconds for timing in self.timings)

    @property
    def realtime_factor(self) -> float:
        total = self.total_synthesis_seconds
        return self.total_audio_seconds / total if total else 0.0


def resolve_speed(preset: str) -> float:
    """Return the Piper length_scale behind a speed preset name."""
    return SPEED_PRESETS.get(preset.strip().lower(), SPEED_PRESETS[DEFAULT_SPEED])


class Speaker:
    """Loads one voice and reuses it for the whole book."""

    def __init__(self, voice: Voice) -> None:
        from piper import PiperVoice

        self.name = voice.name
        espeak_data = resolve_espeak_data_dir()
        extra = {"espeak_data_dir": espeak_data} if espeak_data else {}
        self._voice = PiperVoice.load(voice.model_path, voice.config_path, **extra)
        self.sample_rate = int(self._voice.config.sample_rate)

    @classmethod
    def for_language(cls, language: str = DEFAULT_LANGUAGE,
                     directory: Path = VOICE_DIR,
                     allow_download: bool = True,
                     on_progress: Callable[[str], None] | None = None) -> "Speaker":
        name = voice_for_language(language)
        return cls(ensure_voice(name, directory, on_progress=on_progress,
                                allow_download=allow_download))

    def say_preset(self, text: str, preset: str) -> np.ndarray:
        return self.say(text, resolve_speed(preset))

    def say(self, text: str, length_scale: float) -> np.ndarray:
        """Synthesise one chunk and return its samples as float32."""
        from piper import SynthesisConfig

        config = SynthesisConfig(length_scale=length_scale, normalize_audio=True)
        pieces = [
            np.asarray(chunk.audio_float_array, dtype=np.float32).reshape(-1)
            for chunk in self._voice.synthesize(text, syn_config=config)
        ]
        if not pieces:
            return np.zeros(0, dtype=np.float32)
        return np.concatenate(pieces)


#: OmniVoice fills the GPU; two books at once would only make both slower.
GPU = threading.Lock()


def _kokoro_speaker(directory: Path):
    from .kokoro import KokoroSpeaker
    return KokoroSpeaker(directory)


def _omni_speaker(language: str, directory: Path, steps: int):
    from .omni import OmniSpeaker
    return OmniSpeaker(language, directory, steps=steps)


def uses_gpu(choice: str, language: str) -> bool:
    return engine_for(choice, language) == OMNIVOICE


@contextmanager
def gpu_if_free(choice: str, language: str):
    """Yield True holding the GPU when it is free or not needed; False at once when busy."""
    if not uses_gpu(choice, language):
        yield True
        return
    if not GPU.acquire(blocking=False):
        yield False
        return
    try:
        yield True
    finally:
        GPU.release()


def speaker_for(language: str, choice: str, directory: Path, allow_download: bool, steps: int):
    engine = engine_for(choice, language)
    if engine == OMNIVOICE:
        return _omni_speaker(language, directory, steps)
    if engine == KOKORO:
        return _kokoro_speaker(directory)
    return Speaker.for_language(language, directory, allow_download=allow_download)


@contextmanager
def gpu_turn(choice: str, language: str, on_wait: Callable[[], None] | None = None,
             check: Callable[[], None] | None = None, poll: float = 0.5):
    """Hold the GPU for a book that needs it; other books pass straight through.

    `check` raises to give up (a cancelled book); it runs between tries while
    waiting and again once the turn is ours.
    """
    if not uses_gpu(choice, language):
        yield
        return
    if not GPU.acquire(blocking=False):
        if on_wait:
            on_wait()
        while not GPU.acquire(timeout=poll):
            if check:
                check()
    try:
        if check:
            check()
        yield
    finally:
        GPU.release()


def synthesise_book(book: Book, speaker: Speaker, *, speed: str = DEFAULT_SPEED,
                    announce_titles: bool = True,
                    on_progress: ProgressFn | None = None) -> SynthesisResult:
    length_scale = resolve_speed(speed)
    result = SynthesisResult(sample_rate=speaker.sample_rate)

    for chapter in book.chapters:
        chunks = chunk_text(chapter.text, language=book.language)
        if announce_titles:
            chunks.insert(0, Chunk(chapter.title.rstrip(".") + "."))

        segments: list[np.ndarray] = []
        started = time.monotonic()

        for index, chunk in enumerate(chunks, start=1):
            spoken = speak(chunk.text.replace("\n", " ").strip(), book.language)
            if not spoken:
                continue
            segments.append(speaker.say(spoken, length_scale))
            segments.append(_silence(
                speaker.sample_rate,
                pause_after(chunk, is_title=announce_titles and index == 1)))
            if on_progress:
                on_progress(chapter.title, index, len(chunks))

        audio = np.concatenate(segments) if segments else np.zeros(0, dtype=np.float32)
        elapsed = time.monotonic() - started

        result.chapters.append((chapter.title, audio))
        result.timings.append(ChapterTiming(
            title=chapter.title,
            chunk_count=len(chunks),
            synthesis_seconds=elapsed,
            audio_seconds=len(audio) / float(speaker.sample_rate),
        ))

    return result


def pause_after(chunk: Chunk, is_title: bool = False) -> float:
    """The silence that should follow one chunk."""
    if is_title:
        return PAUSE_AFTER_TITLE
    if not chunk.ends_sentence:
        return PAUSE_MID_SENTENCE
    return PAUSE_AFTER_PARAGRAPH if chunk.ends_paragraph else PAUSE_AFTER_SENTENCE


def _silence(sample_rate: int, seconds: float) -> np.ndarray:
    return np.zeros(int(sample_rate * seconds), dtype=np.float32)
