"""Dropping the parts of a book that were never meant to be heard.

The markup extractors already remove things that are not text at all -- scripts,
styles, code blocks, the navigation document. What survives them is still not
all prose: a copyright page, a running header repeated on every page, a page
number stranded mid-paragraph, a footnote block, a bare web address. Read aloud,
each of those is nonsense between two good sentences.

Everything here is a pure function over text, so the judgement calls can be
tested without a book.

**The bias is deliberate and one-directional.** A page number read aloud is a
blemish; a dropped sentence is a hole in the story the listener cannot recover.
So every rule below is written to be sure rather than thorough: where a line is
ambiguous between prose and furniture, it stays.
"""

from __future__ import annotations

import re

from .book import Chapter, normalise_whitespace

# --- page numbers and running lines ------------------------------------------

#: A line that is nothing but a number, however it is decorated: `12`, `[12]`,
#: `— 12 —`. Four digits is the ceiling; a longer run is a year range, a phone
#: number or a quantity in the prose, not a page.
_PAGE_NUMBER = re.compile(r"^[\s\-–—|(\[]*\d{1,4}[\s\-–—|)\]]*$")

#: Front matter is numbered in lower-case roman, and three things narrow this
#: rule until it is safe:
#:
#:   * lower case only. `IV` on its own line is a chapter heading, and deleting
#:     it would leave the listener with no idea which chapter began.
#:   * `i` alone is excluded: page `i` is almost never printed, and `i` is a
#:     word in Slovak.
#:   * real roman grammar, capped at `l`. Matching any run of those letters
#:     also matches `mix`, `civil` and `vivid`, which are words.
_ROMAN_PAGE = re.compile(
    r"^[\s\-–—|]*(?=[ivxl]{2,7}[\s\-–—|]*$)"
    r"(?:xl|l?x{0,3})(?:ix|iv|v?i{0,3})[\s\-–—|]*$")

_LABELLED_PAGE = re.compile(r"^\s*(?:page|strana|str\.?|s\.)\s*\d{1,4}\s*$",
                            re.IGNORECASE)

#: `48 | The Long Winter` and its mirror. Only a pipe or a bullet counts as the
#: separator: a dash would also match dialogue ("Yes — 12 of them").
_RUNNING_HEADER = re.compile(
    r"^\s*(?:\d{1,4}\s*[|·•]\s*\S.{0,60}|\S.{0,60}?\s*[|·•]\s*\d{1,4})\s*$")

#: Two pages sharing a line prove nothing -- a title page and a first page do
#: that. Four is the smallest count where a repeat is a layout rather than a
#: coincidence, and half the pages is the smallest share.
_RUNNING_LINE_MIN_PAGES = 4
_RUNNING_LINE_SHARE = 0.5

# --- footnotes, citations, links ---------------------------------------------

#: Superscript digits and the dagger family. A leading `*` is deliberately not
#: here: it is ambiguous with emphasis that survived a markup pass.
_FOOTNOTE_MARKERS = "¹²³⁴⁵⁶⁷⁸⁹⁰†‡"
_FOOTNOTE_LINE = re.compile(rf"^\s*[{_FOOTNOTE_MARKERS}]+\s*\S")
_INLINE_MARKER = re.compile(rf"[{_FOOTNOTE_MARKERS}]+")

#: Only an all-digit bracket is a citation. `[...]`, `[sic]` and `[laughs]` are
#: things an author wrote on purpose.
_CITATION = re.compile(r"\[\s*\d{1,3}\s*\]")

#: Stops short of trailing punctuation: a greedy `\S+` swallows the full stop
#: that ends the sentence the address sat in, and two sentences run together
#: into one breathless line.
_LINK = re.compile(
    r"(?:https?://|www\.)\S+?(?=[.,;:!?)\]'\"]*(?:\s|$))|\S+@\S+\.\w{2,}",
    re.IGNORECASE)
_GAP_BEFORE_PUNCTUATION = re.compile(r"\s+([.,;:!?)\]])")
_DOUBLE_SPACE = re.compile(r" {2,}")

# --- copyright, publisher, legal ---------------------------------------------

#: Phrases that appear on a copyright page and essentially nowhere else, at any
#: length -- the reproduction clause runs to several lines of small print.
_LEGAL_ANYWHERE = (
    "©", "all rights reserved", "no part of this", "library of congress",
    "cataloguing-in-publication", "cataloging-in-publication", "isbn", "issn",
    "všetky práva vyhradené", "autorské práva", "vytlačené v",
)

#: Phrases that are only publisher furniture when they *open* the line. In the
#: middle of a line they are ordinary prose: "The book was first published in
#: 1926 and sold well" is a sentence, and losing it would be a hole.
_LEGAL_AT_START = (
    "first published", "published by", "translation copyright", "typeset",
    "printed in", "cover design", "prvé vydanie", "vydavateľstvo", "vydal",
)
_LEGAL_AT_START_MAX = 120

# --- contents sections -------------------------------------------------------

_CONTENTS_TITLES = {
    "contents", "table of contents", "index",
    "obsah", "register",
}

#: `The Beginning . . . . . 3` -- dot leaders running to a page number.
_DOT_LEADERS = re.compile(r"(?:[.·…]\s*){3,}\d{1,4}\s*$")

#: `1. The Beginning` -- numbered, short, and with no sentence end. On its own
#: this is as likely to be a list the author wrote, so it is only ever acted on
#: with corroboration: a neighbouring line already dropped, or a whole section
#: shaped like this one.
_NUMBERED_ENTRY = re.compile(r"^\d{1,3}[.)]\s+\S[^.!?]{0,78}$")

_CONTENTS_SHAPE_RATIO = 0.6
_CONTENTS_MIN_LINES = 3

_TITLE_PUNCTUATION = re.compile(r"[^\w\s]", re.UNICODE)


def strip_non_narrative(text: str) -> str:
    """Remove everything in `text` that is not meant to be read aloud."""
    # Classified before cleaning, never after: a footnote block is recognised
    # by the marker that opens it, and a line that is only a web address is
    # recognised by there being nothing left of it once the address is gone.
    raw = [line.strip() for line in text.split("\n")]
    lines = [_clean_line(line) for line in raw]
    dropped = [bool(line) and (_is_furniture(line) or not lines[index])
               for index, line in enumerate(raw)]

    # Second pass: a contents-shaped line is only furniture next to furniture.
    for index, line in enumerate(lines):
        if dropped[index] or not _NUMBERED_ENTRY.match(line):
            continue
        if _dropped_neighbour(dropped, index):
            dropped[index] = True

    kept = [line for index, line in enumerate(lines) if not dropped[index]]
    return normalise_whitespace("\n".join(kept))


def drop_running_lines(page_texts: list[str]) -> list[str]:
    """Remove the header or footer that a print layout repeats on every page.

    Compared verbatim rather than with the digits masked out: masking would also
    collapse the first line of every chapter's prose into a single repeated
    shape and delete the book.

    A line convicted this way is then removed wherever it appears on the page,
    not only at the edge -- a header that has drifted into the middle of an
    extracted page is the same header, and reads no better there.
    """
    if len(page_texts) < _RUNNING_LINE_MIN_PAGES:
        return page_texts

    edges: dict[str, int] = {}
    for page in page_texts:
        for line in _edge_lines(page):
            edges[line] = edges.get(line, 0) + 1

    threshold = len(page_texts) * _RUNNING_LINE_SHARE
    repeated = {line for line, count in edges.items() if count >= threshold}
    if not repeated:
        return page_texts

    return [
        "\n".join(line for line in page.split("\n")
                  if line.strip().casefold() not in repeated)
        for page in page_texts
    ]



def is_contents_chapter(title: str, text: str) -> bool:
    """Whether a whole section is a contents list rather than a chapter."""
    if _normalised_title(title) in _CONTENTS_TITLES:
        return True

    lines = [line.strip() for line in text.split("\n") if line.strip()]
    if len(lines) < _CONTENTS_MIN_LINES:
        return False

    entries = sum(1 for line in lines
                  if _DOT_LEADERS.search(line) or _NUMBERED_ENTRY.match(line))
    return entries / len(lines) >= _CONTENTS_SHAPE_RATIO


def _clean_line(line: str) -> str:
    """Remove the things that ride along inside an otherwise good sentence."""
    line = _LINK.sub("", line)
    line = _CITATION.sub("", line)
    line = _INLINE_MARKER.sub("", line)

    # A removal leaves a hole: "at https://x. If you" becomes "at  . If you",
    # and a gap before a full stop is an audible stumble in synthesis.
    line = _GAP_BEFORE_PUNCTUATION.sub(r"\1", line)
    return _DOUBLE_SPACE.sub(" ", line).strip()


def _is_furniture(line: str) -> bool:
    if not line:
        return False  # A blank line is a paragraph break, not furniture.

    if (_PAGE_NUMBER.match(line) or _ROMAN_PAGE.match(line)
            or _LABELLED_PAGE.match(line) or _RUNNING_HEADER.match(line)):
        return True

    if _FOOTNOTE_LINE.match(line):
        return True

    lowered = line.casefold()
    if any(phrase in lowered for phrase in _LEGAL_ANYWHERE):
        return True
    if len(line) <= _LEGAL_AT_START_MAX and lowered.startswith(_LEGAL_AT_START):
        return True

    return False


def _dropped_neighbour(dropped: list[bool], index: int) -> bool:
    return ((index > 0 and dropped[index - 1])
            or (index + 1 < len(dropped) and dropped[index + 1]))


def _edge_lines(page: str) -> set[str]:
    """The first and last real lines of a page -- where furniture lives."""
    lines = [line.strip().casefold() for line in page.split("\n") if line.strip()]
    if not lines:
        return set()
    return {lines[0], lines[-1]}


def _normalised_title(title: str) -> str:
    return _TITLE_PUNCTUATION.sub("", title).strip().casefold()


def clean_chapters(chapters: list[Chapter]) -> list[Chapter]:
    """Every reader's last step: chapters with nothing unspeakable left in them.

    A section that is entirely furniture -- a copyright page, a contents list --
    comes back empty and is dropped rather than announced as a silent chapter.
    """
    cleaned: list[Chapter] = []
    for chapter in chapters:
        if is_contents_chapter(chapter.title, chapter.text):
            continue
        text = strip_non_narrative(chapter.text)
        if text:
            cleaned.append(Chapter(title=chapter.title, text=text))
    return cleaned


__all__ = ["clean_chapters", "drop_running_lines", "is_contents_chapter",
           "strip_non_narrative"]
