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
from dataclasses import dataclass
from functools import reduce

#: How much text to hand the voice at once. Not a limit on a sentence -- see
#: `MAX_SENTENCE_CHARACTERS` -- but how many whole sentences to batch together.
MAX_CHUNK_CHARACTERS = 400

#: The point at which a sentence is so long that it has to be broken anyway.
#:
#: Piper restarts its prosody at every call, so a sentence split across two
#: calls arrives as two flat halves with an audible seam. Measured across the
#: sample books, the longest real sentence is 919 characters (Alice), and none
#: reaches 1000: at this ceiling no genuine sentence is ever cut, and only a
#: runaway with no sentence end at all is broken up.
MAX_SENTENCE_CHARACTERS = 1000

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


@dataclass(frozen=True)
class Chunk:
    """One call to the voice, and what the silence after it should be.

    The prosody belongs here rather than in the synthesiser because only the
    splitter still knows what it cut on: once a chunk is a bare string, the
    difference between "the paragraph ended" and "the sentence ran on" is gone.
    """
    text: str
    ends_sentence: bool = True
    ends_paragraph: bool = False


def chunk_text(text: str, max_characters: int = MAX_CHUNK_CHARACTERS,
               language: str = "en",
               max_sentence: int = MAX_SENTENCE_CHARACTERS) -> list[Chunk]:
    """Pack whole sentences into chunks of roughly `max_characters`.

    Whole is the operative word: a sentence longer than the packing size gets a
    chunk to itself rather than being cut at the size, because the cut is
    audible and the extra length is not.
    """
    chunks: list[Chunk] = []
    current = ""

    def flush(ends_paragraph: bool) -> None:
        nonlocal current
        if current:
            chunks.append(Chunk(current, ends_sentence=True,
                                ends_paragraph=ends_paragraph))
            current = ""

    for sentence, ends_paragraph in _sentences_with_paragraphs(text, language):
        parts = _fit(sentence, max_sentence)
        for position, part in enumerate(parts):
            # Only the last piece of a broken sentence finishes it. The others
            # stop mid-thought and go out alone, so the silence after them can
            # be almost nothing.
            if position < len(parts) - 1:
                flush(False)
                chunks.append(Chunk(part, ends_sentence=False))
                continue

            if not current:
                current = part
            elif len(current) + 1 + len(part) <= max_characters:
                current = f"{current} {part}"
            else:
                flush(False)
                current = part

            # A paragraph ends the chunk, always. Packing the next paragraph on
            # would leave the break inside a chunk, where it becomes no pause at
            # all -- worse than the uniform gap this replaced.
            if ends_paragraph:
                flush(True)

    flush(False)
    return chunks


def _sentences_with_paragraphs(text: str, language: str):
    """Sentences, each with whether a paragraph break followed it."""
    for block in _paragraphs(text):
        sentences = split_sentences(block, language)
        for index, sentence in enumerate(sentences):
            yield sentence, index == len(sentences) - 1


def _paragraphs(text: str) -> list[str]:
    """Paragraphs, with the false breaks of a badly converted book mended.

    Some books put every printed line in its own paragraph. A break with no
    sentence end before it and a lower-case letter after it is one of those,
    and pausing there would stop the voice mid-sentence. A heading has no full
    stop either, but the paragraph after it starts with a capital.
    """
    def mend(blocks: list[str], block: str) -> list[str]:
        if blocks and _runs_on(blocks[-1], block):
            return [*blocks[:-1], f"{blocks[-1]} {block}"]
        return [*blocks, block]

    blocks = [block.strip() for block in _PARAGRAPH.split(text) if block.strip()]
    return reduce(mend, blocks, [])


def _runs_on(before: str, after: str) -> bool:
    return not _PARAGRAPH_END.search(before) and after[:1].islower()


_PARAGRAPH = re.compile(r"\n\s*\n")
_PARAGRAPH_END = re.compile(r"[.!?…:\"'”“’‘»«›‹)\]–—]\s*$")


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
