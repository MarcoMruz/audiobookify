"""How long making a book takes on this Mac, measured, not guessed."""

from __future__ import annotations

import subprocess
import sys
import threading
import time
import traceback
from dataclasses import replace
from functools import lru_cache
from pathlib import Path
from typing import Callable, ContextManager, Iterator

from .book import Book, select_chapters
from .chunking import chunk_text
from .speech import speak
from .language import normalise_code
from .synth import DEFAULT_SPEED
from .voicechoice import (KOKORO, OMNIVOICE, PIPER, engine_for, offered,
                          resolve_steps)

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


class Superseded(Exception):
    """A newer estimate request arrived; this one has nothing left to do."""


class Latest:
    """Which estimate request is the newest, so older ones can stand down."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._current = 0

    def begin(self) -> int:
        with self._lock:
            self._current += 1
            return self._current

    def check(self, token: int) -> None:
        if token != self._current:
            raise Superseded()


#: Seconds of work per character, by (voice, language, steps): from every measured
#: estimate and every finished book, so a busy GPU can still answer at once.
_PACES: dict[tuple[str, str, int], float] = {}
_PACES_LOCK = threading.Lock()


def remember_pace(choice: str, language: str, steps: int, *, characters: int,
                  seconds: float) -> None:
    if characters > 0 and seconds > 0:
        with _PACES_LOCK:
            _PACES[(choice, language, steps)] = seconds / characters


def known_pace(choice: str, language: str, steps: int) -> float | None:
    with _PACES_LOCK:
        return _PACES.get((choice, language, steps))


def known_paces(steps: int) -> dict[str, float]:
    """Every pace measured at these steps, as the phone keys them: ``natural-en``."""
    with _PACES_LOCK:
        return {f"{choice}-{language}": pace for (choice, language, at), pace in _PACES.items() if at == steps}


def _forget_paces() -> None:
    with _PACES_LOCK:
        _PACES.clear()


def _guess(total_characters: int, engine: str, chip: str, steps: int) -> float:
    return total_characters / CHARACTERS_PER_AUDIO_SECOND * fallback_factor(engine, chip, steps)


def estimate_book(book: Book, language: str, chapters: list[int] | None, speed: str,
                  steps: int, voice_dir: Path, *,
                  build_speaker: Callable, gpu: Callable[[str, str], ContextManager[bool]],
                  installed: Callable[[str, str, Path], bool],
                  chip: Callable[[], str] = chip_name,
                  clock: Callable[[], float] = time.monotonic,
                  voices: list[str] | None = None,
                  check: Callable[[], None] | None = None) -> Iterator[dict]:
    """One result per offered voice: timed on this Mac when installed, else guessed.

    Yielded one at a time, voices that need no GPU first. `gpu` never waits:
    while a Natural book holds it, that voice answers with its last known pace
    or the chip guess, reason "busy".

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

    def measure(choice: str) -> float | None:
        with gpu(choice, language) as ours:
            if not ours:
                return None
            speaker = build_speaker(language, choice, voice_dir, False, steps)
            speaker.say_preset(".", speed)
            started = clock()
            speaker.say_preset(spoken, speed)
            elapsed = clock() - started
        remember_pace(choice, language, steps, characters=len(passage), seconds=elapsed)
        return work_seconds(total, len(passage), elapsed)

    def guess(choice: str, reason: str) -> dict:
        return {"voice": choice, "measured": False, "reason": reason,
                "work_seconds": _guess(total, engine_for(choice, language), chip(), steps)}

    def busy(choice: str) -> dict:
        pace = known_pace(choice, language, steps)
        if pace is None:
            return guess(choice, "busy")
        return {"voice": choice, "measured": False, "reason": "busy", "work_seconds": total * pace}

    def result(choice: str) -> dict:
        if check:
            check()
        if not (spoken and installed(choice, language, voice_dir)):
            return guess(choice, "not_installed")
        try:
            seconds = measure(choice)
            if seconds is None:
                return busy(choice)
            return {"voice": choice, "work_seconds": seconds,
                    "measured": True, "reason": "measured"}
        except Superseded:
            raise
        except Exception:  # noqa: BLE001 - a failed test falls back to the guess
            traceback.print_exc(file=sys.stderr)
            return guess(choice, "failed")

    return (result(choice) for choice in wanted)


def request_estimates(book: Book, request: dict, voice_dir: Path,
                      check: Callable[[], None], **engines) -> Iterator[dict]:
    """The `estimate` command: its fields in, results out, each tagged with the request id.

    Ends quietly when a newer request has taken over.
    """
    results = estimate_book(
        book, normalise_code(request.get("language") or "") or book.language,
        request.get("chapters"), request.get("speed") or DEFAULT_SPEED,
        resolve_steps(request.get("natural_steps")), voice_dir,
        voices=request.get("voices"), check=check, **engines)
    try:
        for result in results:
            yield {**result, "id": request.get("id")}
    except Superseded:
        return
