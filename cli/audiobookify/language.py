"""Work out what language a book is in, so the right voice is picked for it.

Metadata is used when the file supplies it, but ebook metadata is frequently
wrong or absent, and a scanned PDF has none at all. The text-based detector is
the fallback, and it has to work on Slovak prose that happens to contain none of
the obviously-Slovak letters.
"""

from __future__ import annotations

import re
from collections import Counter

SLOVAK = "sk"
ENGLISH = "en"
SUPPORTED = (SLOVAK, ENGLISH)
DEFAULT_LANGUAGE = ENGLISH

#: Letters that decide the question on sight. Carons and Slovak's own vowels do
#: not occur in English at all, not even in the accented loanwords English has
#: absorbed. Seeing one of these is conclusive.
SLOVAK_STRONG_CHARACTERS = set("äčďĺľňôŕšťž")

#: Plain acute accents are NOT conclusive: English happily writes "café",
#: "résumé", "naïve" and "olé". These only count as supporting evidence, never
#: on their own -- an earlier version treated them as decisive and misrouted
#: any English book containing the word "café" to the Slovak voice.
SLOVAK_WEAK_CHARACTERS = set("áéíóúý")

#: Short, extremely common words. Function words are the reliable signal because
#: they survive any subject matter.
SLOVAK_STOPWORDS = {
    "a", "aby", "ak", "ale", "alebo", "ako", "aj", "bol", "bola", "boli", "byť",
    "do", "ho", "i", "iba", "ja", "je", "jeho", "jej", "keď", "ktorá", "ktoré",
    "ktorý", "len", "má", "me", "mu", "my", "na", "nie", "no", "od", "on", "ona",
    "po", "pod", "pre", "pri", "sa", "si", "so", "sme", "sú", "tak", "takže",
    "to", "tu", "už", "v", "vo", "však", "vy", "za", "zo", "že",
}
ENGLISH_STOPWORDS = {
    "a", "about", "all", "an", "and", "are", "as", "at", "be", "been", "but",
    "by", "for", "from", "had", "has", "have", "he", "her", "his", "i", "in",
    "is", "it", "its", "not", "of", "on", "or", "she", "so", "that", "the",
    "their", "them", "there", "they", "this", "to", "was", "were", "what",
    "which", "with", "would", "you",
}

#: Words shared by both lists ("a", "i", "no", "to", "so", "on", "by") carry no
#: information, so they are excluded from the comparison entirely.
_AMBIGUOUS = SLOVAK_STOPWORDS & ENGLISH_STOPWORDS
_SLOVAK_MARKERS = SLOVAK_STOPWORDS - _AMBIGUOUS
_ENGLISH_MARKERS = ENGLISH_STOPWORDS - _AMBIGUOUS

_WORD = re.compile(r"[^\W\d_]+", re.UNICODE)

#: Below this many recognisable words the sample is too small to judge --
#: unless one language is the only one showing up at all (see below).
MIN_WORDS_FOR_DETECTION = 12

#: A decisive margin when the sample is short: if one language has at least
#: this many marker words and the other has none, that is a real signal even
#: though the total is small. Without this, short Slovak written without
#: diacritics silently fell through to English.
CLEAR_WIN_MARGIN = 3

#: One Slovak letter is not enough to call a whole book Slovak. English prose
#: quoting a single Slovak word ("she said ďakujem") was being flipped
#: entirely, which would read the whole audiobook in the wrong voice. Require
#: either several distinct words carrying Slovak letters, or a meaningful share
#: of the text, before treating the characters as decisive.
MIN_SLOVAK_MARKED_WORDS = 3
MIN_SLOVAK_MARKED_RATIO = 0.02
#: ...and never let a single word decide, however Slovak it looks. In a short
#: English passage one quoted word can exceed the ratio on its own.
MIN_SLOVAK_MARKED_FOR_RATIO = 2


def normalise_code(value: str | None) -> str | None:
    """Turn 'sk-SK', 'slk', 'en_GB' into 'sk' / 'en'. None when unrecognised."""
    if not value:
        return None
    code = re.split(r"[-_]", value.strip().lower())[0]
    if code in ("sk", "slk", "slo"):
        return SLOVAK
    if code in ("en", "eng"):
        return ENGLISH
    return None


def detect_language(text: str) -> str:
    """Best guess at the language of a block of prose."""
    words = [word.lower() for word in _WORD.findall(text)]
    if not words:
        return DEFAULT_LANGUAGE

    marked = sum(1 for word in words
                 if any(c in SLOVAK_STRONG_CHARACTERS for c in word))
    if marked >= MIN_SLOVAK_MARKED_WORDS or (
        marked >= MIN_SLOVAK_MARKED_FOR_RATIO
        and marked / len(words) >= MIN_SLOVAK_MARKED_RATIO
    ):
        return SLOVAK

    counts = Counter(words)
    slovak_hits = sum(counts[word] for word in _SLOVAK_MARKERS)
    english_hits = sum(counts[word] for word in _ENGLISH_MARKERS)

    if slovak_hits + english_hits < MIN_WORDS_FOR_DETECTION:
        # Too little to be confident -- unless only one language shows up at
        # all, and it shows up several times.
        if slovak_hits >= CLEAR_WIN_MARGIN and english_hits == 0:
            return SLOVAK
        if english_hits >= CLEAR_WIN_MARGIN and slovak_hits == 0:
            return ENGLISH
        return DEFAULT_LANGUAGE

    # Acute accents break a tie but never overturn a clear stopword verdict.
    if slovak_hits == english_hits:
        weak = sum(1 for character in text.lower()
                   if character in SLOVAK_WEAK_CHARACTERS)
        return SLOVAK if weak else ENGLISH
    return SLOVAK if slovak_hits > english_hits else ENGLISH


def resolve_language(declared: str | None, text: str, override: str | None = None) -> str:
    """Pick a language from, in order: an explicit override, metadata, the text.

    Metadata is trusted when it names a language we support, because a publisher
    saying "this is Slovak" beats a guess. Everything else falls through to
    reading the words.
    """
    chosen = normalise_code(override)
    if chosen:
        return chosen
    chosen = normalise_code(declared)
    if chosen:
        return chosen
    return detect_language(text)
