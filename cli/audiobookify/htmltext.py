"""Turning markup into words worth reading aloud.

Shared by the EPUB reader and the Markdown reader: both end up with HTML, and
both need the same thing from it -- the prose, with paragraph breaks intact and
everything that would sound like nonsense removed.
"""

from __future__ import annotations

from lxml import etree, html as lxml_html

from .book import normalise_whitespace

#: Never spoken. Scripts and styles are obvious; `nav` is a table of contents
#: that would be read out as a wall of chapter names.
STRIP_TAGS = ("script", "style", "head", "nav", "svg")

#: Also never spoken, for Markdown: a code block read aloud is pure noise.
#: Inline `code` is left alone, because it is usually one ordinary word.
CODE_TAGS = ("pre",)

#: Elements that end a line. Without this, `text_content()` runs every
#: paragraph together into one unbroken block and sentence splitting has
#: nothing to work with.
BLOCK_TAGS = (
    "p", "div", "h1", "h2", "h3", "h4", "h5", "h6",
    "li", "br", "tr", "td", "th", "blockquote", "section", "article",
)


def parse_fragment(markup: str):
    """Parse a fragment of HTML, always returning a single root element."""
    return lxml_html.fromstring(f"<div>{markup}</div>")


def strip(doc, tags: tuple[str, ...]) -> None:
    for element in doc.xpath("|".join(f"//{tag}" for tag in tags)):
        parent = element.getparent()
        if parent is not None:
            parent.remove(element)


def mark_block_breaks(doc) -> None:
    for element in doc.iter():
        if element.tag in BLOCK_TAGS:
            element.tail = (element.tail or "") + "\n"


def text_of(element) -> str:
    """The readable text of an element, with paragraph breaks preserved."""
    return normalise_whitespace(element.text_content())


def first_heading(doc) -> str:
    for tag in ("h1", "h2", "h3"):
        found = doc.find(f".//{tag}")
        if found is not None:
            heading = text_of(found)
            if heading:
                return heading
    return ""


def document_text(raw: bytes | str,
                  strip_code: bool = False) -> tuple[str, str]:
    """Return (readable text, first heading) for one HTML document."""
    doc = lxml_html.fromstring(raw)
    strip(doc, STRIP_TAGS + (CODE_TAGS if strip_code else ()))
    mark_block_breaks(doc)
    return text_of(doc), first_heading(doc)


__all__ = [
    "BLOCK_TAGS", "CODE_TAGS", "STRIP_TAGS", "document_text", "etree",
    "first_heading", "mark_block_breaks", "parse_fragment", "strip", "text_of",
]
