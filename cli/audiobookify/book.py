"""The one shape every parser produces."""

from __future__ import annotations

import re
from dataclasses import dataclass, field

from .errors import NoChaptersChosenError


@dataclass
class Chapter:
    title: str
    text: str


@dataclass
class Book:
    title: str
    author: str
    chapters: list[Chapter] = field(default_factory=list)
    language: str = "en"
    cover: bytes | None = None
    cover_mime: str | None = None
    #: The shelf it goes on, from the publisher's subjects; None when it gave none.
    genre: str | None = None
    #: True when the text came out of optical character recognition rather than
    #: from the file's own text layer. The UI uses this to say "reading the
    #: pages first" instead of showing an error.
    was_scanned: bool = False

    @property
    def total_characters(self) -> int:
        return sum(len(c.text) for c in self.chapters)


def select_chapters(chapters: list["Chapter"],
                    chosen: list[int] | None) -> list["Chapter"]:
    """Narrow a book to the chapters the reader ticked.

    `None` means the whole book, which is what happens when nothing asks for a
    subset. An empty or entirely invalid selection is an error rather than an
    empty audiobook: silently producing nothing would look like a failure with
    no explanation.

    The result is always in book order. She may tick the last chapter first,
    but the audiobook still reads in the order the author wrote.
    """
    if chosen is None:
        return chapters

    wanted = {index for index in chosen if 0 <= index < len(chapters)}
    if not wanted:
        raise NoChaptersChosenError()
    return [chapter for index, chapter in enumerate(chapters) if index in wanted]


_WS = re.compile(r"[ \t\r\f\v]+")
_BLANKS = re.compile(r"\n{3,}")


def normalise_whitespace(text: str) -> str:
    """Collapse runs of spaces and cap blank lines, keeping paragraph breaks."""
    text = _WS.sub(" ", text)
    text = "\n".join(line.strip() for line in text.split("\n"))
    return _BLANKS.sub("\n\n", text).strip()


#: The titles a reader makes up when the book has none, in English because the
#: reader does not know the language yet. Matched whole, so an author's own
#: "Part 1: The Road North" is never touched.
_INVENTED_TITLE = re.compile(r"^(Beginning|Part|Chapter)(?: (\d+))?$")
_INVENTED_WORDS = {
    "sk": {"Beginning": "Začiatok", "Part": "Časť", "Chapter": "Kapitola"},
}


def localise_titles(chapters: list[Chapter], language: str) -> list[Chapter]:
    """Say invented titles in the book's language; a Slovak voice reading
    "Part 1" is the only English the listener would hear."""
    words = _INVENTED_WORDS.get(language)
    if not words:
        return chapters

    def localise(title: str) -> str:
        match = _INVENTED_TITLE.match(title)
        if not match:
            return title
        word = words[match.group(1)]
        return f"{word} {match.group(2)}" if match.group(2) else word

    return [Chapter(title=localise(chapter.title), text=chapter.text)
            for chapter in chapters]
