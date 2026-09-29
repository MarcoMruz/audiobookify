"""Markdown reading.

Markdown is rendered to HTML first and then read with the same extractor the
EPUB reader uses. That is deliberately lazy: the hard part of "what counts as a
paragraph" is already solved there, and a second hand-rolled parser full of
regexes would be a second thing to get subtly wrong.

The interesting work here is deciding where chapters begin, and leaving out the
parts of a Markdown file that would be gibberish read aloud.
"""

from __future__ import annotations

import unicodedata
from pathlib import Path

from .book import Book, Chapter, localise_titles, normalise_whitespace
from .errors import NoTextFoundError, UnreadableFileError
from .htmltext import (CODE_TAGS, STRIP_TAGS, first_heading, mark_block_breaks,
                       parse_fragment, strip, text_of)
from .language import resolve_language
from .narrative import clean_chapters

SUFFIXES = (".md", ".markdown", ".mdown", ".mkd")

#: Sections shorter than this are headings with nothing real under them -- a
#: sub-sub-heading, a divider, a one-line note -- and become part of the
#: section before them rather than a chapter of their own.
#:
#: Kept deliberately low. Unlike an EPUB, where a short spine entry is almost
#: always front matter, a short Markdown section is usually something the
#: author meant to write. An earlier value of 200 swallowed a legitimate
#: 192-character chapter.
MIN_CHAPTER_CHARACTERS = 80

_HEADINGS = ("h1", "h2", "h3", "h4", "h5", "h6")


def extract_markdown(path: str) -> Book:
    try:
        raw = Path(path).read_text(encoding="utf-8")
    except UnicodeDecodeError:
        try:
            raw = Path(path).read_text(encoding="utf-8", errors="replace")
        except OSError as exc:
            raise UnreadableFileError() from exc
    except OSError as exc:
        raise UnreadableFileError() from exc

    # Composed (NFC), so front matter and headings compare as the text does.
    raw = unicodedata.normalize("NFC", raw)
    metadata, body = split_front_matter(raw)
    doc = _render(body)

    title = metadata.get("title") or _title_from(doc) or Path(path).stem
    chapters = clean_chapters(_chapters(doc))
    if not chapters:
        raise NoTextFoundError()

    sample = "\n".join(chapter.text[:2000] for chapter in chapters[:3])
    language = resolve_language(metadata.get("language"), sample)
    return Book(
        title=normalise_whitespace(title) or "Audiobook",
        author=normalise_whitespace(metadata.get("author", "")) or "Unknown",
        chapters=localise_titles(chapters, language),
        language=language,
    )


def split_front_matter(raw: str) -> tuple[dict[str, str], str]:
    """Peel off a leading `--- key: value ---` block.

    Parsed with a deliberately small line reader rather than a YAML library:
    only title, author and language are ever used, and pulling in a YAML parser
    to read three strings would be a poor trade. Anything it does not
    understand is simply skipped -- and never read aloud, which is the part
    that matters.
    """
    lines = raw.splitlines()
    if not lines or lines[0].strip() not in ("---", "+++"):
        return {}, raw

    fence = lines[0].strip()
    for index in range(1, len(lines)):
        if lines[index].strip() == fence:
            metadata: dict[str, str] = {}
            for line in lines[1:index]:
                key, separator, value = line.partition(":")
                if separator:
                    metadata[key.strip().lower()] = value.strip().strip("\"'")
            return metadata, "\n".join(lines[index + 1:])

    # An unterminated fence is not front matter; treat it as ordinary content.
    return {}, raw


def _render(body: str):
    from markdown_it import MarkdownIt

    html = MarkdownIt("commonmark").enable("table").render(body)
    doc = parse_fragment(html)

    # Code blocks are unreadable aloud; images have no spoken form. Link text
    # survives because `text_content()` keeps the words and drops the URL,
    # which is exactly right -- nobody wants a web address read out.
    strip(doc, STRIP_TAGS + CODE_TAGS + ("img",))
    mark_block_breaks(doc)
    return doc


def _title_from(doc) -> str:
    """A single leading h1 is the document's title, not a chapter."""
    headings = doc.findall(".//h1")
    return text_of(headings[0]) if len(headings) == 1 else ""


def chapter_level(doc) -> int:
    """Which heading level starts a chapter. 0 means "do not split".

    A document with several `#` headings splits on those. One `#` acting as a
    title followed by several `##` splits on the `##`. Anything else is a
    single run of prose.
    """
    counts = {tag: len(doc.findall(f".//{tag}")) for tag in _HEADINGS}
    if counts["h1"] >= 2:
        return 1
    if counts["h2"] >= 2:
        return 2
    if counts["h1"] == 1 and counts["h2"] <= 1 and counts["h3"] >= 2:
        return 3
    return 0


def _chapters(doc) -> list[Chapter]:
    level = chapter_level(doc)
    if level == 0:
        text = text_of(doc)
        title = first_heading(doc) or "Beginning"
        return [Chapter(title=title, text=text)] if text else []

    marker = f"h{level}"
    sections: list[tuple[str, list]] = []
    preamble: list = []

    # Only elements: an HTML comment in the source is neither heading nor text.
    for element in (e for e in doc if isinstance(e.tag, str)):
        if element.tag == marker:
            sections.append((text_of(element), []))
        elif sections:
            sections[-1][1].append(element)
        else:
            preamble.append(element)

    chapters: list[Chapter] = []

    front = normalise_whitespace("\n\n".join(text_of(e) for e in preamble))
    if len(front) >= MIN_CHAPTER_CHARACTERS:
        chapters.append(Chapter(title="Beginning", text=front))

    for heading, elements in sections:
        text = normalise_whitespace("\n\n".join(text_of(e) for e in elements))
        if not text:
            continue
        # A heading with almost nothing under it belongs to the section above.
        if len(text) < MIN_CHAPTER_CHARACTERS and chapters:
            previous = chapters[-1]
            chapters[-1] = Chapter(previous.title,
                                   f"{previous.text}\n\n{heading}\n\n{text}")
            continue
        chapters.append(Chapter(title=heading or f"Chapter {len(chapters) + 1}",
                                text=text))

    return chapters
