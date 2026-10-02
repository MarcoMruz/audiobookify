"""Which voice reads a book, and which engine is behind it, per language."""

from __future__ import annotations

QUICK, NATURAL, EXPRESSIVE = "quick", "natural", "expressive"
PIPER, KOKORO, OMNIVOICE = "piper", "kokoro", "omnivoice"

#: Chosen by Marco, 2026-10-02. Natural first: it is the first-time choice on the Mac.
ENGINES = {
    "sk": {NATURAL: OMNIVOICE, QUICK: PIPER},
    "en": {NATURAL: KOKORO, QUICK: PIPER, EXPRESSIVE: OMNIVOICE},
}
DEFAULT_CHOICE = NATURAL

#: OmniVoice refines its sound in passes. 16 sounded right to Marco on
#: 2026-10-02 at half the time of 32; `defaults write ... naturalSteps` changes it.
DEFAULT_NATURAL_STEPS = 16
MAX_NATURAL_STEPS = 64

#: OmniVoice and Kokoro take a rate (larger is faster), unlike Piper's length scale.
#: "normal" is each model's own pace; the other two are judged by ear.
OMNI_SPEEDS = {"slower": 0.88, "normal": 1.0, "faster": 1.12}
KOKORO_SPEEDS = {"slower": 0.88, "normal": 1.0, "faster": 1.12}


def _engines(language: str) -> dict[str, str]:
    return ENGINES.get(language, ENGINES["en"])


def offered(language: str) -> tuple[str, ...]:
    return tuple(_engines(language))


def engine_for(choice: str, language: str) -> str:
    return _engines(language)[resolve_choice(choice, language)]


def resolve_choice(name: str | None, language: str) -> str:
    value = (name or "").strip().lower()
    return value if value in _engines(language) else DEFAULT_CHOICE


def resolve_steps(value) -> int:
    try:
        steps = int(value)
    except (TypeError, ValueError):
        return DEFAULT_NATURAL_STEPS
    if steps < 1:
        return DEFAULT_NATURAL_STEPS
    return min(steps, MAX_NATURAL_STEPS)


def omni_speed(preset: str) -> float:
    return OMNI_SPEEDS.get((preset or "").strip().lower(), OMNI_SPEEDS["normal"])


def kokoro_speed(preset: str) -> float:
    return KOKORO_SPEEDS.get((preset or "").strip().lower(), KOKORO_SPEEDS["normal"])
