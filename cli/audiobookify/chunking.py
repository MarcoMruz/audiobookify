"""Split a chapter into pieces worth synthesising one at a time.

Piper has no hard input limit -- it splits on sentence boundaries internally --
so this is not a model constraint the way it was under Kokoro. It earns its
place for three other reasons:

  * progress. A chapter synthesised as one call reports nothing until it
    finishes; in 400-character pieces the reader sees steady movement.
  * memory. Audio accumulates as float32, so a whole chapter in flight is a
    large allocation for no benefit.
  * prosody. 400 characters is long enough to carry sentence intonation and
    short enough that a failure costs almost nothing to retry.
"""

from __future__ import annotations

import re

MAX_CHUNK_CHARACTERS = 400

#: Break after ., !, ? or a paragraph end, but not after a common abbreviation
#: or an initial, which would chop a sentence in half mid-thought.
_SENTENCE_END = re.compile(r"(?<=[.!?])[\"')\]]*\s+|\n\s*\n")
_ENGLISH_ABBREVIATIONS = {
    "mr", "mrs", "ms", "dr", "prof", "sr", "jr", "st", "mt",
    "vs", "etc", "eg", "ie", "no", "vol", "fig", "approx",
}
#: Slovak abbreviates far more heavily than English, and several of these end
#: mid-clause ("napr." = for example, "t. j." = that is), so treating their full
#: stop as a sentence end would shred the prose.
_SLOVAK_ABBREVIATIONS = {
    "napr", "atď", "tzv", "resp", "str", "č", "obr", "tab", "tj", "t", "j",
    "s", "r", "o", "a", "spol", "ul", "sv", "pozn", "prekl", "vyd", "hod",
    "min", "mil", "mld", "tis", "ks", "cca", "max", "min",
}
_ABBREVIATIONS_BY_LANGUAGE = {
    "en": _ENGLISH_ABBREVIATIONS,
    "sk": _ENGLISH_ABBREVIATIONS | _SLOVAK_ABBREVIATIONS,
}
#: Fallback break points inside an over-long sentence, best first.
_CLAUSE_BREAKS = ("; ", ": ", ", ", " — ", " - ", " ")


def _abbreviations(language: str) -> set[str]:
    return _ABBREVIATIONS_BY_LANGUAGE.get(language, _ENGLISH_ABBREVIATIONS)


def split_sentences(text: str, language: str = "en") -> list[str]:
    sentences: list[str] = []
    pending = ""

    for piece in _SENTENCE_END.split(text):
        piece = piece.strip()
        if not piece:
            continue
        candidate = f"{pending} {piece}".strip() if pending else piece
        if _ends_with_abbreviation(candidate, language):
            pending = candidate
            continue
        sentences.append(candidate)
        pending = ""

    if pending:
        sentences.append(pending)
    return sentences


def chunk_text(text: str, max_characters: int = MAX_CHUNK_CHARACTERS,
               language: str = "en") -> list[str]:
    """Pack sentences into chunks no longer than `max_characters`."""
    chunks: list[str] = []
    current = ""

    for sentence in split_sentences(text, language):
        for part in _fit(sentence, max_characters):
            if not current:
                current = part
            elif len(current) + 1 + len(part) <= max_characters:
                current = f"{current} {part}"
            else:
                chunks.append(current)
                current = part

    if current:
        chunks.append(current)
    return chunks


def _fit(sentence: str, max_characters: int) -> list[str]:
    """Break one over-long sentence at the most natural point available."""
    if len(sentence) <= max_characters:
        return [sentence]

    for separator in _CLAUSE_BREAKS:
        cut = sentence.rfind(separator, 0, max_characters + 1)
        if cut > 0:
            head = sentence[: cut + len(separator)].strip()
            tail = sentence[cut + len(separator):].strip()
            if head and tail:
                return [head, *_fit(tail, max_characters)]

    # A single unbroken run longer than the budget (a URL, a long compound):
    # a hard cut is the only option left.
    return [sentence[:max_characters], *_fit(sentence[max_characters:], max_characters)]


def _ends_with_abbreviation(text: str, language: str = "en") -> bool:
    if not text.endswith("."):
        return False
    words = text[:-1].split()
    if not words:
        return False
    last = words[-1].lower().strip("(\"'[")

    # A bare digit run before the stop is an ordinal ("19. storočia", "3. kapitola"),
    # which is ordinary Slovak and never ends a sentence.
    if last.isdigit():
        return language == "sk"

    return last in _abbreviations(language) or (len(last) == 1 and last.isalpha())
