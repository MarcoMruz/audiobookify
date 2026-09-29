"""Turning markup into words worth reading aloud.

Shared by the EPUB reader and the Markdown reader: both end up with HTML, and
both need the same thing from it -- the prose, with paragraph breaks intact and
everything that would sound like nonsense removed.
"""

from __future__ import annotations

import re
import unicodedata

from lxml import etree, html as lxml_html

from .book import normalise_whitespace

#: Never spoken. Scripts and styles are obvious; `nav` is a table of contents
#: that would be read out as a wall of chapter names.
STRIP_TAGS = ("script", "style", "head", "nav", "svg")

#: Also never spoken, for Markdown: a code block read aloud is pure noise.
#: Inline `code` is left alone, because it is usually one ordinary word.
CODE_TAGS = ("pre",)

#: Elements that end a paragraph. The blank line after each is what the chunker
#: reads as a paragraph end, and so what earns the longer pause after it.
PARAGRAPH_TAGS = (
    "p", "div", "h1", "h2", "h3", "h4", "h5", "h6",
    "li", "tr", "blockquote", "section", "article", "pre", "dt", "dd",
    "figure", "figcaption", "hr", "header", "footer", "aside",
)
#: Elements that end a line but not a paragraph.
LINE_TAGS = ("br", "td", "th")
BLOCK_TAGS = PARAGRAPH_TAGS + LINE_TAGS

def parse_fragment(markup: str):
    """Parse a fragment of HTML, always returning a single root element."""
    return lxml_html.fromstring(f"<div>{markup}</div>")


def strip(doc, tags: tuple[str, ...]) -> None:
    # drop_tree, not parent.remove: remove() takes the element's tail with it,
    # which is the real text that follows it -- the rest of a sentence after
    # an inline image, the paragraph after a script.
    for element in doc.xpath("|".join(f"//{tag}" for tag in tags)):
        if element.getparent() is not None:
            element.drop_tree()


def mark_block_breaks(doc) -> None:
    """Turn the markup's structure into line breaks, and only that.

    A newline in the source is layout -- the file was wrapped at 70 columns --
    and is joined into a space first. Otherwise every wrapped line would look
    like a paragraph of its own, and the real paragraph ends would look like
    nothing special.
    """
    for element in doc.iter():
        if element.text and not _inside_pre(element):
            element.text = element.text.replace("\n", " ")
        if element.tail and not _inside_pre(element.getparent()):
            element.tail = element.tail.replace("\n", " ")

    for element in doc.iter():
        if element.tag in PARAGRAPH_TAGS:
            _break_before(element)
            element.tail = "\n\n" + (element.tail or "")
        elif element.tag in LINE_TAGS:
            element.tail = "\n" + (element.tail or "")


def _break_before(element) -> None:
    """End whatever text comes just before a block, so it is not glued on."""
    previous, parent = element.getprevious(), element.getparent()
    if previous is not None:
        previous.tail = (previous.tail or "") + "\n\n"
    elif parent is not None:
        parent.text = (parent.text or "") + "\n\n"


def _inside_pre(element) -> bool:
    return element is not None and (
        element.tag == "pre" or any(a.tag == "pre" for a in element.iterancestors()))


def text_of(element) -> str:
    """The readable text of an element, with paragraph breaks preserved.

    Composed (NFC): a letter stored as base plus accent would otherwise fail
    every comparison the reading rules make -- "atď." would not be seen as an
    abbreviation.
    """
    return unicodedata.normalize("NFC", normalise_whitespace(element.text_content()))


def first_heading(doc) -> str:
    for tag in ("h1", "h2", "h3"):
        found = doc.find(f".//{tag}")
        if found is not None:
            heading = " ".join(text_of(found).split())
            if heading:
                return heading
    return ""


#: A charset the document names for itself, in an XML declaration or a meta tag.
_DECLARED_CHARSET = re.compile(rb"""(?:encoding|charset)\s*=\s*["']?([A-Za-z0-9_.:-]+)""",
                               re.IGNORECASE)


#: A byte-order mark names the encoding without any declaration.
_BOMS = (b"\xef\xbb\xbf", b"\xff\xfe", b"\xfe\xff")


def _parse(raw: bytes | str):
    """A document that names no charset is UTF-8, as EPUB requires; left to
    itself the HTML parser assumes Latin-1 and turns "Prvý" into "PrvÃ½".

    `huge_tree`, because old HTML with unclosed inline tags nests past the
    parser's default depth, and everything below that depth is silently lost.
    """
    named = (not isinstance(raw, bytes) or raw.startswith(_BOMS)
             or _DECLARED_CHARSET.search(raw[:1024]))
    parser = lxml_html.HTMLParser(huge_tree=True, encoding=None if named else "utf-8")
    return lxml_html.fromstring(raw, parser=parser)


def document_text(raw: bytes | str,
                  strip_code: bool = False) -> tuple[str, str]:
    """Return (readable text, first heading) for one HTML document."""
    doc = _parse(raw)
    strip(doc, STRIP_TAGS + (CODE_TAGS if strip_code else ()))
    mark_block_breaks(doc)
    return text_of(doc), first_heading(doc)


__all__ = [
    "BLOCK_TAGS", "CODE_TAGS", "LINE_TAGS", "PARAGRAPH_TAGS", "STRIP_TAGS", "document_text", "etree",
    "first_heading", "mark_block_breaks", "parse_fragment", "strip", "text_of",
]
