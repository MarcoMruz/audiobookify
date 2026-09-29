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
    "©", "library of congress",
    "cataloguing-in-publication", "cataloging-in-publication",
)
#: Legal phrases that are also ordinary words, so each is pinned to the shape
#: it takes on a copyright page: "no part of this book may", an ISBN with its
#: number, "all rights reserved" closing the line.
_LEGAL_PATTERN = re.compile(
    r"no part of this \w+ may"
    r"|\bis[bs]n\b[\s:-]*(?:\d[\s-]?){7,12}[\dX]",
    re.IGNORECASE)
_RIGHTS_RESERVED = re.compile(
    r"(?:all rights reserved|všetky práva vyhradené)\.?\s*$", re.IGNORECASE)
#: Legal on a short line, but ordinary words inside a sentence of prose.
_LEGAL_IN_SHORT_LINE = ("autorské práva", "vytlačené v")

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

#: A heading that is only a chapter number. A bare numeral needs its full stop,
#: because "I" on its own line is as likely the first word of a sentence.
#: Upper case, real roman grammar and no M or D -- no book has 500 chapters --
#: or "Mild.", "MIX." and "CD." would count.
_NUMERAL = r"(?:(?=[CLXVI])C{0,2}(?:XC|XL|L?X{0,3})(?:IX|IV|V?I{0,3})|\d+)"
_CHAPTER_NUMBER = re.compile(
    rf"^(?:(?i:chapter|part|book|kapitola|časť|kniha|diel)\s+{_NUMERAL}\.?|{_NUMERAL}\.)$")

# --- Project Gutenberg -------------------------------------------------------

#: Gutenberg wraps every book in a licence header and a licence of about
#: seventeen minutes read aloud. Both are fenced by these marker lines, which is
#: what makes dropping them safe: prose never contains one.
_GUTENBERG_START = re.compile(
    r"^\*{3}\s*START OF (?:THE|THIS) PROJECT GUTENBERG EBOOK\b[^*\n]*\**\s*",
    re.IGNORECASE | re.MULTILINE)
_GUTENBERG_END = re.compile(
    r"^\*{3}\s*END OF (?:THE|THIS) PROJECT GUTENBERG EBOOK\b.*$",
    re.IGNORECASE | re.MULTILINE)


def strip_non_narrative(text: str) -> str:
    """Remove everything in `text` that is not meant to be read aloud."""
    text = _strip_gutenberg(text)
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
        if _dropped_neighbour(lines, dropped, index):
            dropped[index] = True

    kept = [line for index, line in enumerate(lines) if not dropped[index]]
    return normalise_whitespace("\n".join(kept))


def _strip_gutenberg(text: str) -> str:
    end = _GUTENBERG_END.search(text)
    if end:
        text = text[:end.start()]
    start = _GUTENBERG_START.search(text)
    return text[start.end():] if start else text


def drop_repeated_title(title: str, text: str) -> str:
    """Drop the heading at the top of `text` when it is the announced title.

    The title is spoken before every chapter, and most books also print it as
    the first line -- so without this, every chapter opens by saying its name
    twice. A printed heading often breaks over two lines ("CHAPTER I." /
    "Down the Rabbit-Hole"), so leading lines are joined until they spell the
    title. Stopping short of the whole title only counts for a chapter number
    ("I.", "Kapitola 3"): a first line of prose often starts with the very words
    the chapter is named after.
    """
    wanted = _comparable(title)
    if not wanted:
        return text

    lines = text.split("\n")
    heard, last_heading_line = "", None
    for index, line in enumerate(lines):
        if not line.strip():
            continue
        candidate = f"{heard} {_comparable(line)}".strip()
        if candidate != wanted and not wanted.startswith(f"{candidate} "):
            break
        heard, last_heading_line = candidate, index
        if heard == wanted:
            break

    if last_heading_line is None:
        return text
    if heard != wanted and not _CHAPTER_NUMBER.match(
            " ".join(line.strip() for line in lines[:last_heading_line + 1] if line.strip())):
        return text
    return normalise_whitespace("\n".join(lines[last_heading_line + 1:]))


def _comparable(text: str) -> str:
    return " ".join(_normalised_title(text).split())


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
    if _LEGAL_PATTERN.search(line):
        return True
    if len(line) <= _LEGAL_AT_START_MAX and _RIGHTS_RESERVED.search(line):
        return True
    if len(line) <= _LEGAL_AT_START_MAX and any(
            phrase in lowered for phrase in _LEGAL_IN_SHORT_LINE):
        return True
    if len(line) <= _LEGAL_AT_START_MAX and lowered.startswith(_LEGAL_AT_START):
        return True

    return False


def _dropped_neighbour(lines: list[str], dropped: list[bool], index: int) -> bool:
    """Whether the nearest real line on either side was dropped; a blank line
    between paragraphs is not a neighbour."""
    def nearest(indices) -> bool:
        return next((dropped[i] for i in indices if lines[i]), False)
    return (nearest(range(index - 1, -1, -1))
            or nearest(range(index + 1, len(lines))))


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
        text = drop_repeated_title(chapter.title, strip_non_narrative(chapter.text))
        if text:
            cleaned.append(Chapter(title=chapter.title, text=text))
    return cleaned


# --- title pages, imprints, contents -----------------------------------------
#
# Every rule here needs positive evidence of furniture. "This page has little
# prose on it" is not evidence: a chapter's first page, a short last page, a
# poem and a line of dialogue all look like that.

#: A contents heading may follow a few short lines of title page, no more.
_CONTENTS_HEADING_WITHIN = 6
_CONTENTS_PREAMBLE_MAX = 300
_CONTENTS_MIN_ENTRIES = 3
_CONTENTS_ENTRY_MAX = 70
_CONTENTS_ENTRY_SHARE = 0.8
#: Page numbers on this share of entries make a list a contents list anywhere.
#: OCR often puts the number on a line of its own, which halves the share.
_CONTENTS_NUMBERED_SHARE = 0.4
#: Without page numbers, a contents list may have the odd entry that reads like
#: a sentence; a page of story has dozens.
_CONTENTS_MAX_SENTENCES = 2
#: A misread digit in a scan can put one page number out of order.
_CONTENTS_MAX_DESCENTS = 1
_LEADER_SHARE = 0.6
_CONTINUATION_MAX_JUMP = 3

_TRAILING_PAGE = re.compile(r"(?:\s*(?:[.·…]\s*){3,}|\s+)(\d{1,4})$")
#: Dot leaders with no page after them: OCR puts the page on the next line and
#: often misreads some of the dots.
_TRAILING_LEADER = re.compile(r"[\s.·…*]{3,}$")
_LEADER_ENTRY = re.compile(r"\S.*?(?:[.·…]\s*){3,}\d{1,4}$")
_BARE_NUMBER = re.compile(r"^\d{1,4}$")
_NUMERAL_LINE = re.compile(r"^(?:[IVXLC]+|\d{1,3})\.$")
_SENTENCE_END_LINE = re.compile(r"[.!?…][\"'”“’»]*$")
#: A full stop after a lower-case word, mid-line: wrapped prose, not a title.
#: ("XII. The Adventure" is a numbered title and does not match.)
_SENTENCE_INSIDE = re.compile(r"[^\W\d_A-ZÁÄČĎÉÍĹĽŇÓÔŔŠŤÚÝŽ]{2}[.!?…]\s+\S")

#: A title page or dedication: a few short lines, at most one of them a sentence
#: ("Povesť.", "Mojej matke.").
_TITLE_PAGE_LINES = 8
_TITLE_PAGE_LINE_MAX = 50
_TITLE_PAGE_MAX_SENTENCES = 1

#: Where furniture can be at all: before the story starts, within the first
#: pages, and after it ends, within the last.
_FRONT_MATTER_PAGES = 5
_BACK_MATTER_PAGES = 3
#: A page of story: several sentences, or plenty of long lines.
_STORY_SENTENCES = 3
_PROSE_LINE = 40
_PROSE_CHARACTERS = 400

#: Evidence of an imprint. Loose words at the start of a line are only weak
#: evidence -- "Vydala sa na cestu" is someone setting off, not a publisher --
#: so an imprint needs either an anchor (©, an ISBN, a rights line) or two
#: labelled lines of the "Sadzba: ..." kind.
_IMPRINT_ANCHOR = re.compile(
    r"©|\bISBN[\s:-]*\d|\bCIP\b|catalogu?e record|library of congress"
    r"|all rights reserved|všetky práva vyhradené", re.IGNORECASE)
_IMPRINT_LABEL = re.compile(r"^([^:\n]{1,30}):\s*\S")
_IMPRINT_KEYWORD = re.compile(
    r"vydal|vydav|vydan|sadzb|tlač|zdroj|prekl|ilustr|obálk|redakt|korekt|grafi|"
    r"návrh|editor|publish|print|cover|translat|typeset|design", re.IGNORECASE)
_IMPRINT_START = re.compile(
    r"^(?:vydal[oa]?|vydavateľstvo|\S+ vydanie|tlačiareň|vytlačil[oa]?|"
    r"published|printed|first published|typeset)\b", re.IGNORECASE)
_IMPRINT_MAX_CHARACTERS = 800
_IMPRINT_OTHER_SHARE = 0.5


def _lines(text: str) -> list[str]:
    return [line.strip() for line in text.split("\n") if line.strip()]


def _ends_sentence(line: str) -> bool:
    return bool(_SENTENCE_END_LINE.search(line)) and not _NUMERAL_LINE.match(line)


def _is_sentence(line: str) -> bool:
    return bool(_SENTENCE_INSIDE.search(line)) or _ends_sentence(line)


def is_contents_page(text: str, allow_unnumbered: bool = False) -> bool:
    """A contents page: a heading, then a list of titles pointing at pages.

    A list with no page numbers only counts where the caller knows it is at the
    edge of the book: in the middle, a poem titled "Obsah" looks the same.
    """
    lines = _lines(text)
    heading = next((index for index, line in enumerate(lines[:_CONTENTS_HEADING_WITHIN])
                    if _normalised_title(line) in _CONTENTS_TITLES
                    and not line.endswith((".", ",", ";", "?", "!", "…"))), None)
    if heading is None:
        leaders = sum(1 for line in lines if _LEADER_ENTRY.match(line))
        return len(lines) >= _CONTENTS_MIN_ENTRIES and leaders / len(lines) >= _LEADER_SHARE

    if sum(len(line) for line in lines[:heading]) > _CONTENTS_PREAMBLE_MAX:
        return False
    entries = lines[heading + 1:]
    if len(entries) < _CONTENTS_MIN_ENTRIES:
        return False
    # Measured without the leaders and page: dot leaders run an entry to the
    # edge of the page, and a PDF reader may run two entries into one line.
    short = sum(1 for line in entries if len(_entry_title(line)) <= _CONTENTS_ENTRY_MAX)
    if short / len(entries) < _CONTENTS_ENTRY_SHARE:
        return False

    numbered = sum(1 for line in entries
                   if _TRAILING_PAGE.search(line) or _BARE_NUMBER.match(line))
    if numbered >= max(2, _CONTENTS_NUMBERED_SHARE * len(entries)):
        # Old contents pages describe each chapter in a sentence; the ascending
        # page numbers are what make them a list.
        return _pages_ascend(entries)
    if not allow_unnumbered:
        return False
    titles = [_TRAILING_LEADER.sub("", line) for line in entries]
    return sum(1 for title in titles if _is_sentence(title)) <= _CONTENTS_MAX_SENTENCES


_LEADER_RUN = re.compile(r"(?:\s*[.·…]){3,}\s*")


def _entry_title(line: str) -> str:
    """The words of an entry: its page and every run of leaders taken out."""
    return _LEADER_RUN.sub(" ", _TRAILING_PAGE.sub("", line)).strip()


def _page_numbers(lines: list[str]) -> list[int]:
    return [int(match.group(1) if match.lastindex else match.group(0))
            for line in lines
            for match in [_TRAILING_PAGE.search(line) or _BARE_NUMBER.match(line)]
            if match]


def _pages_ascend(lines: list[str], after: int = 0) -> bool:
    pages = [after, *_page_numbers(lines)]
    descents = sum(1 for earlier, later in zip(pages, pages[1:]) if later < earlier)
    return descents <= _CONTENTS_MAX_DESCENTS


def _continues_contents(text: str, previous: str) -> bool:
    """The next page of a contents list: no heading, just more entries."""
    lines = _lines(text)
    if len(lines) < _CONTENTS_MIN_ENTRIES:
        return False
    def is_entry(line: str) -> bool:
        return len(line) <= _CONTENTS_ENTRY_MAX and bool(_TRAILING_PAGE.search(line))

    earlier, later = _page_numbers(_lines(previous)), _page_numbers(lines)
    if not (earlier and later and is_entry(lines[0])):
        return False
    # Years listed after a contents page also ascend; a continuation's pages
    # carry on from where the contents stopped.
    return (sum(map(is_entry, lines)) / len(lines) >= _CONTENTS_ENTRY_SHARE
            and later[0] <= earlier[-1] * _CONTINUATION_MAX_JUMP
            and _pages_ascend(lines, after=earlier[-1]))


def _is_title_page(text: str) -> bool:
    lines = _lines(text)
    return (0 < len(lines) <= _TITLE_PAGE_LINES
            and all(len(line) <= _TITLE_PAGE_LINE_MAX for line in lines)
            and sum(map(_ends_sentence, lines)) <= _TITLE_PAGE_MAX_SENTENCES)


def _is_imprint(text: str) -> bool:
    if len(text) > _IMPRINT_MAX_CHARACTERS:
        return False
    anchors = weak = 0
    labels: set[str] = set()
    other_sentences = others = 0
    lines = _lines(text)
    for line in lines:
        label = _IMPRINT_LABEL.match(line)
        if _IMPRINT_ANCHOR.search(line):
            anchors += 1
        elif label and _IMPRINT_KEYWORD.search(label.group(1)):
            labels.add(label.group(1).casefold())
        elif _IMPRINT_START.match(line):
            weak += 1
        else:
            others += 1
            other_sentences += _is_sentence(line)
    if anchors:
        # An anthology prints a source and a © line under a poem; an imprint is
        # mostly lines like those.
        return (anchors + len(labels) + weak >= 2
                and others <= len(lines) * _IMPRINT_OTHER_SHARE)
    # Without an anchor, labels are all there is, and a play or an interview is
    # labelled too -- but its other lines are speech.
    return len(labels) >= 2 and not other_sentences


def _is_story(text: str) -> bool:
    lines = _lines(text)
    return (sum(map(_is_sentence, lines)) >= _STORY_SENTENCES
            or sum(len(line) for line in lines if len(line) >= _PROSE_LINE)
            >= _PROSE_CHARACTERS)


def book_matter(texts: list[str]) -> list[bool]:
    """Which pages (or sections) are the book's furniture rather than the book.

    Skipped: a numbered contents page anywhere, with the pages that continue
    it; before the story, the imprint, an unnumbered contents list, and the
    title page and dedication ahead of the imprint; after the story, the
    imprint and contents. Positions are kept so a caller can blank pages
    without moving bookmarks.
    """
    count = len(texts)
    contents = [is_contents_page(text) for text in texts]
    story = [index for index, text in enumerate(texts)
             if _is_story(text) and not contents[index]]
    front = range(min(story[0] if story else count, _FRONT_MATTER_PAGES))
    back = range(max(story[-1] + 1, count - _BACK_MATTER_PAGES), count) if story else range(0)

    matter = list(contents)
    for index in range(1, count):
        if matter[index - 1] and not matter[index]:
            matter[index] = _continues_contents(texts[index], texts[index - 1])

    imprints = [index for index in [*front, *back] if _is_imprint(texts[index])]
    for index in imprints:
        matter[index] = True

    # An unnumbered list under "Obsah" is a contents list only in a book with a
    # story in it. In a book of poems it may be a poem called "Obsah".
    if story:
        for index in [*front, *back]:
            matter[index] = matter[index] or is_contents_page(texts[index],
                                                              allow_unnumbered=True)

    # A title page or dedication is recognised by where it stands: ahead of the
    # imprint. Without an imprint, a short first page may just as well be a poem.
    front_imprints = [index for index in imprints if index in front]
    if front_imprints:
        for index in range(front_imprints[0]):
            matter[index] = matter[index] or _is_title_page(texts[index])

    if all(matter[index] for index, text in enumerate(texts) if text.strip()):
        return [False] * count
    return matter

__all__ = ["book_matter", "clean_chapters", "drop_repeated_title", "drop_running_lines",
           "is_contents_chapter", "is_contents_page", "strip_non_narrative"]
