"""Text as it should be said, rather than as it was written.

The voice does not read text; espeak-ng turns text into phonemes and Piper
speaks those. espeak already does most of the hard part -- it expands numbers,
decimals, percentages and roman numerals, in both languages -- so this module
is deliberately not a number-to-words engine. It is a short list of the places
where espeak is confidently wrong, each one found by phonemising real text
through the real voice and reading what came back:

    Chapter XIV.   -> "chapter ROMAN fourteen"     (it says the word "roman")
    No. 5          -> "no five"                    (the word "no", not "number")
    Dr. Watson     -> "doctor. watson"             (a full stop inside a name)
    3-4 days       -> "three DASH four days"
    $15.50         -> "dollar fifteen point five zero"
    napr.          -> "nápr"                       (a nonsense word)
    15,50 eura     -> "pätnásť ČIARKA päťdesiat"   (it reads the comma aloud)
    10. mája       -> "desať mája"                 (cardinal, not ordinal)

Everything here is a pure function over a string, so each fix can be tested
without loading a voice.
"""

from __future__ import annotations

import re

# --- roman numerals ----------------------------------------------------------

#: Only converted next to a word that announces a division of a book. A bare
#: `I` is the English pronoun and `MIX` is a word, so a roman numeral on its own
#: is left exactly where it is.
_HEADING_WORDS = (
    "chapter", "part", "book", "volume", "act", "scene", "canto",
    "kapitola", "časť", "diel", "kniha", "zväzok", "dejstvo", "spev",
)
_ROMAN = re.compile(
    rf"\b({'|'.join(_HEADING_WORDS)})\s+"
    r"(?=[IVXLCDM]{1,7}\b)(M{0,3})(CM|CD|D?C{0,3})(XC|XL|L?X{0,3})(IX|IV|V?I{0,3})\b",
    re.IGNORECASE)

_ROMAN_VALUES = {"M": 1000, "D": 500, "C": 100, "L": 50, "X": 10, "V": 5, "I": 1}


def _roman_to_int(value: str) -> int:
    total = previous = 0
    for character in reversed(value.upper()):
        digit = _ROMAN_VALUES[character]
        total += digit if digit >= previous else -digit
        previous = max(previous, digit)
    return total


def _spell_roman(match: re.Match) -> str:
    numeral = "".join(match.groups()[1:])
    return f"{match.group(1)} {_roman_to_int(numeral)}" if numeral else match.group(0)


# --- English -----------------------------------------------------------------

#: Expanded here rather than left to espeak because espeak keeps the full stop,
#: which lands a sentence-ending fall in the middle of a person's name.
_ENGLISH_TITLES = {
    "Mr.": "Mister", "Mrs.": "Missus", "Ms.": "Miz", "Dr.": "Doctor",
    "Prof.": "Professor", "Rev.": "Reverend", "Lt.": "Lieutenant",
    "Capt.": "Captain", "Sgt.": "Sergeant",
}
_ENGLISH_TITLE = re.compile(
    r"\b(" + "|".join(re.escape(short) for short in _ENGLISH_TITLES) + r")(?=\s)")

#: `No.` is only "number" in front of a figure. At the head of a sentence it is
#: usually the ordinary word, and turning "No. It was empty." into "Number" is a
#: worse error than the one being fixed.
_NUMBER_SIGN_EN = re.compile(r"\bNo\.(?=\s+\d)")

_CURRENCIES = {"$": ("dollars", "dollar"), "£": ("pounds", "pound"),
               "€": ("euros", "euro")}
_MONEY = re.compile(r"([$£€])\s?(\d[\d,]*)(?:\.(\d{2}))?")

#: Both sides must be figures: `well-known` is a word, `1939-1945` is a range.
_RANGE = re.compile(r"(?<=\d)\s?[-–—]\s?(?=\d)")


# --- Slovak ------------------------------------------------------------------

_SLOVAK_ABBREVIATIONS = {
    "napr.": "napríklad",
    "atď.": "a tak ďalej",
    "tzv.": "takzvaný",
    "resp.": "respektíve",
    "tj.": "to jest",
    "t. j.": "to jest",
    "č.": "číslo",
    "str.": "strana",
    "hod.": "hodín",
    "obr.": "obrázok",
    "napr": "napríklad",
}
#: Longest first, so `t. j.` is matched before `j.` could be.
_SLOVAK_ABBREVIATION = re.compile(
    r"(?<![\w])(" + "|".join(
        re.escape(short) for short in
        sorted(_SLOVAK_ABBREVIATIONS, key=len, reverse=True)) + r")",
    re.IGNORECASE)

#: A comma between two figures is a decimal point in Slovak, and espeak reads it
#: out as the word for "comma". Thousands are separated by a space here, so a
#: comma between digits is never a grouping mark.
_DECIMAL_COMMA = re.compile(r"(?<=\d),(?=\d)")

_SLOVAK_MONTHS = (
    "januára", "februára", "marca", "apríla", "mája", "júna",
    "júla", "augusta", "septembra", "októbra", "novembra", "decembra",
)
_SLOVAK_DATE = re.compile(
    rf"\b(\d{{1,2}})\.\s+({'|'.join(_SLOVAK_MONTHS)})\b", re.IGNORECASE)

#: Genitive, because that is the case a spoken date takes: "desiateho mája".
_SLOVAK_ORDINALS = {
    1: "prvého", 2: "druhého", 3: "tretieho", 4: "štvrtého", 5: "piateho",
    6: "šiesteho", 7: "siedmeho", 8: "ôsmeho", 9: "deviateho", 10: "desiateho",
    11: "jedenásteho", 12: "dvanásteho", 13: "trinásteho", 14: "štrnásteho",
    15: "pätnásteho", 16: "šestnásteho", 17: "sedemnásteho",
    18: "osemnásteho", 19: "devätnásteho", 20: "dvadsiateho",
    30: "tridsiateho",
}


def _slovak_ordinal(day: int) -> str | None:
    if day in _SLOVAK_ORDINALS:
        return _SLOVAK_ORDINALS[day]
    tens, units = divmod(day, 10)
    if tens in (2, 3) and units:
        return f"{_SLOVAK_ORDINALS[tens * 10]} {_SLOVAK_ORDINALS[units]}"
    return None


def _spell_slovak_date(match: re.Match) -> str:
    ordinal = _slovak_ordinal(int(match.group(1)))
    return f"{ordinal} {match.group(2)}" if ordinal else match.group(0)


#: The abbreviation's own full stop is sometimes doing double duty as the end
#: of the sentence -- "hrušky atď." -- and expanding it away would take the
#: sentence's ending intonation with it.
_SENTENCE_FOLLOWS = re.compile(r"\s*$|\s+[\"'“(]?[A-ZÁÄČĎÉÍĽĹŇÓÔŔŠŤÚÝŽ]")


def _spell_slovak_abbreviation(match: re.Match) -> str:
    word = _SLOVAK_ABBREVIATIONS[match.group(1).lower()]
    if not match.group(1).endswith("."):
        return word
    rest = match.string[match.end():]
    return f"{word}." if _SENTENCE_FOLLOWS.match(rest) else word


def _spell_money(match: re.Match) -> str:
    symbol, whole, pence = match.group(1), match.group(2), match.group(3)
    plural, singular = _CURRENCIES[symbol]
    unit = singular if whole.replace(",", "") == "1" else plural
    return f"{whole} {unit} {pence}" if pence else f"{whole} {unit}"


def speak(text: str, language: str = "en") -> str:
    """Rewrite `text` into the words the voice should actually say."""
    if not text:
        return text

    text = _ROMAN.sub(_spell_roman, text)
    text = _RANGE.sub(" až " if language == "sk" else " to ", text)

    if language == "sk":
        text = _SLOVAK_DATE.sub(_spell_slovak_date, text)
        text = _DECIMAL_COMMA.sub(" celá ", text)
        text = _SLOVAK_ABBREVIATION.sub(_spell_slovak_abbreviation, text)
    else:
        text = _MONEY.sub(_spell_money, text)
        text = _NUMBER_SIGN_EN.sub("Number", text)
        text = _ENGLISH_TITLE.sub(lambda m: _ENGLISH_TITLES[m.group(1)], text)

    return text


__all__ = ["speak"]
