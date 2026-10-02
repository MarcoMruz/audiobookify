"""How long making a book takes on this Mac, measured, not guessed."""

from __future__ import annotations

import subprocess
import time
from dataclasses import replace
from functools import lru_cache
from pathlib import Path
from typing import Callable, ContextManager, Iterator

from .book import Book, select_chapters
from .chunking import chunk_text
from .speech import speak
from .voicechoice import KOKORO, OMNIVOICE, PIPER, engine_for, offered

#: Seconds of work per second of audio, measured 2026-10-02 on an M5 (OmniVoice at 16 steps).
M5_FACTORS = {PIPER: 0.021, KOKORO: 0.19, OMNIVOICE: 0.5}
#: Unmeasured older chips: cautious until a live test replaces it.
OLDER_CHIP_SLOWDOWN = 3.0
#: The app's measured reading pace (bookinfo.estimated_seconds): 5 chars/word, 173 wpm.
CHARACTERS_PER_AUDIO_SECOND = 5.0 * 173.0 / 60.0


def passage_for(book: Book, language: str, limit: int = 400) -> str:
    for chapter in book.chapters:
        passage = ""
        for chunk in chunk_text(chapter.text, language=language):
            candidate = (passage + " " + chunk.text).strip()
            if passage and len(candidate) > limit:
                return passage
            passage = candidate
        if passage:
            return passage[:limit]
    return ""


def work_seconds(total_characters: int, test_characters: int, test_seconds: float) -> float:
    if test_characters <= 0:
        return 0.0
    return total_characters / test_characters * test_seconds


def fallback_factor(engine: str, chip: str, steps: int) -> float:
    base = M5_FACTORS[engine] * (1 if "M5" in chip else OLDER_CHIP_SLOWDOWN)
    return base * steps / 16 if engine == OMNIVOICE else base


@lru_cache(maxsize=1)
def chip_name() -> str:
    try:
        return subprocess.run(["sysctl", "-n", "machdep.cpu.brand_string"],
                              capture_output=True, text=True).stdout.strip()
    except OSError:
        return ""


def _guess(total_characters: int, engine: str, chip: str, steps: int) -> float:
    return total_characters / CHARACTERS_PER_AUDIO_SECOND * fallback_factor(engine, chip, steps)


def estimate_book(book: Book, language: str, chapters: list[int] | None, speed: str,
                  steps: int, voice_dir: Path, *,
                  build_speaker: Callable, gpu: Callable[[str, str], ContextManager],
                  installed: Callable[[str, str, Path], bool],
                  chip: Callable[[], str] = chip_name,
                  clock: Callable[[], float] = time.monotonic,
                  voices: list[str] | None = None) -> Iterator[dict]:
    """One result per offered voice: timed on this Mac when installed, else guessed.

    Yielded one at a time, voices that need no GPU first, so the quick ones
    arrive while a Natural test is still waiting for its turn.

    `chapters` is the reader's selection; only those chapters are timed and counted.
    """
    book = replace(book, language=language, chapters=select_chapters(book.chapters, chapters))
    total = sum(len(chunk.text)
                for chapter in book.chapters
                for chunk in chunk_text(chapter.text, language=language))
    passage = passage_for(book, language)
    spoken = speak(passage.replace("\n", " ").strip(), language) if passage else ""
    wanted = sorted((choice for choice in offered(language) if voices is None or choice in voices),
                    key=lambda choice: engine_for(choice, language) == OMNIVOICE)

    def measure(choice: str) -> float:
        speaker = build_speaker(language, choice, voice_dir, False, steps)
        speaker.say_preset(".", speed)
        with gpu(choice, language):
            started = clock()
            speaker.say_preset(spoken, speed)
            elapsed = clock() - started
        return work_seconds(total, len(passage), elapsed)

    def result(choice: str) -> dict:
        if spoken and installed(choice, language, voice_dir):
            try:
                return {"voice": choice, "work_seconds": measure(choice), "measured": True}
            except Exception:  # noqa: BLE001 - a failed test falls back to the guess
                pass
        return {"voice": choice, "measured": False,
                "work_seconds": _guess(total, engine_for(choice, language), chip(), steps)}

    return (result(choice) for choice in wanted)
