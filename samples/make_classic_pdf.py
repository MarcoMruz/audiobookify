"""A classic Slovak book as a real PDF: the shape a reader actually downloads.

The small fixtures prove single behaviours. This one is a whole book laid out
the way print books are, so every filter meets its real opponent at once: a
title page, an imprint, a contents page with dot leaders, running headers,
page numbers, footnotes, verse, first-line indents instead of blank lines,
and bookmarks for the chapters.

Text: Pavol Dobšinský, "Prostonárodné slovenské povesti" -- public domain,
from Slovak Wikisource (dobsinsky_povesti.txt).

    ../cli/.venv/bin/python make_classic_pdf.py
"""

from __future__ import annotations

import re
from pathlib import Path

import Quartz
from AppKit import (NSAttributedString, NSFont, NSFontAttributeName,
                    NSGraphicsContext)
from pypdf import PdfReader, PdfWriter

PAGE_WIDTH, PAGE_HEIGHT = 432.0, 648.0  # 6 x 9 in, a trade paperback
MARGIN_X, MARGIN_TOP, MARGIN_BOTTOM = 54.0, 66.0, 60.0
BODY_SIZE, LINE_HEIGHT, INDENT = 11.0, 15.0, 16.0
NOTE_SIZE, NOTE_LINE = 9.0, 12.0
#: 200 dpi, what a flatbed scanner at its default setting produces.
SCAN_SCALE = 200 / 72

TITLE = "Prostonárodné slovenské povesti"
AUTHOR = "Pavol Dobšinský"
SOURCE = Path(__file__).with_name("dobsinsky_povesti.txt")

_SECTION = re.compile(r"^== (.+) ==$")
_NOTE = re.compile(r"^\[ \d+ \] ")


def sections() -> list[tuple[str, list[str]]]:
    """(heading, paragraphs) from the Wikisource plain-text export."""
    result: list[tuple[str, list[str]]] = []
    for line in SOURCE.read_text(encoding="utf-8").splitlines():
        match = _SECTION.match(line.strip())
        if match:
            result.append((match.group(1), []))
        elif line.strip() and result:
            result[-1][1].append(line.strip())
    return result


def font(size: float, bold: bool = False):
    name = "Times New Roman Bold" if bold else "Times New Roman"
    return NSFont.fontWithName_size_(name, size) or NSFont.systemFontOfSize_(size)


def width_of(text: str, face) -> float:
    return NSAttributedString.alloc().initWithString_attributes_(
        text, {NSFontAttributeName: face}).size().width


def wrap(text: str, face, width: float, first_indent: float = 0.0) -> list[str]:
    lines, current = [], ""
    for word in text.split():
        candidate = f"{current} {word}".strip()
        room = width - (first_indent if not lines else 0.0)
        if current and width_of(candidate, face) > room:
            lines.append(current)
            current = word
        else:
            current = candidate
    return [*lines, current] if current else lines


class Book:
    def __init__(self, path: str):
        url = Quartz.CFURLCreateWithFileSystemPath(
            None, path, Quartz.kCFURLPOSIXPathStyle, False)
        self.box = Quartz.CGRectMake(0, 0, PAGE_WIDTH, PAGE_HEIGHT)
        self.context = Quartz.CGPDFContextCreateWithURL(url, self.box, None)
        self.page = 0
        self.header = ""
        self.y = 0.0
        self.open = False
        self.bookmarks: list[tuple[str, int]] = []

    def draw(self, text: str, x: float, y: float, face) -> None:
        NSAttributedString.alloc().initWithString_attributes_(
            text, {NSFontAttributeName: face}).drawAtPoint_((x, y))

    def centred(self, text: str, y: float, face) -> None:
        self.draw(text, (PAGE_WIDTH - width_of(text, face)) / 2, y, face)

    def new_page(self, furniture: bool = True) -> None:
        self.end_page()
        Quartz.CGContextBeginPage(self.context, self.box)
        Quartz.CGContextSetRGBFillColor(self.context, 1, 1, 1, 1)
        Quartz.CGContextFillRect(self.context, self.box)
        self.previous = NSGraphicsContext.currentContext()
        NSGraphicsContext.setCurrentContext_(
            NSGraphicsContext.graphicsContextWithCGContext_flipped_(self.context, False))
        self.page += 1
        self.open = True
        self.y = PAGE_HEIGHT - MARGIN_TOP
        if furniture:
            # Running header on top, folio at the foot: the furniture a reader
            # must never hear.
            header = TITLE if self.page % 2 == 0 else self.header
            self.centred(header, PAGE_HEIGHT - 40, font(8.5))
            self.centred(str(self.page), 32, font(9))

    def end_page(self) -> None:
        if self.open:
            NSGraphicsContext.setCurrentContext_(self.previous)
            Quartz.CGContextEndPage(self.context)
            self.open = False

    def line(self, text: str, face, height: float, x: float = MARGIN_X) -> None:
        if self.y - height < MARGIN_BOTTOM:
            self.new_page()
        self.draw(text, x, self.y - height, face)
        self.y -= height

    def paragraph(self, text: str) -> None:
        is_note = bool(_NOTE.match(text))
        face = font(NOTE_SIZE if is_note else BODY_SIZE)
        height = NOTE_LINE if is_note else LINE_HEIGHT
        indent = 0.0 if is_note else INDENT
        for index, part in enumerate(wrap(text, face, PAGE_WIDTH - 2 * MARGIN_X, indent)):
            self.line(part, face, height, MARGIN_X + (indent if index == 0 else 0.0))

    def chapter(self, heading: str, paragraphs: list[str]) -> None:
        self.header = heading
        self.new_page()
        self.bookmarks.append((heading, self.page - 1))
        self.y -= 60
        self.centred(heading, self.y, font(16, bold=True))
        self.y -= 36
        for text in paragraphs:
            self.paragraph(text)

    def close(self) -> None:
        self.end_page()
        Quartz.CGPDFContextClose(self.context)


def front_matter(book: Book, contents: list[tuple[str, int]]) -> None:
    book.new_page(furniture=False)
    book.centred(AUTHOR, 470, font(14))
    book.centred(TITLE, 430, font(20, bold=True))
    book.centred("Zväzok prvý", 400, font(12))

    book.new_page(furniture=False)
    for index, text in enumerate([
        f"{AUTHOR}: {TITLE}",
        "Prvé vydanie: Levoča 1858",
        "Text je voľným dielom. Zdroj: Slovenský Wikizdroj",
        "Sadzba: Audiobookify, testovacie vydanie",
    ]):
        book.draw(text, MARGIN_X, 140 - index * 14, font(8.5))

    book.new_page(furniture=False)
    book.centred("Obsah", 520, font(14, bold=True))
    face = font(BODY_SIZE)
    for index, (heading, page) in enumerate(contents):
        leader = f"{heading} {'. ' * 30}"
        number = str(page)
        y = 470 - index * 20
        room = PAGE_WIDTH - 2 * MARGIN_X - width_of(number, face) - 6
        while width_of(leader, face) > room:
            leader = leader[:-2]
        book.draw(leader, MARGIN_X, y, face)
        book.draw(number, PAGE_WIDTH - MARGIN_X - width_of(number, face), y, face)


def typeset(path: str, contents: list[tuple[str, int]]) -> list[tuple[str, int]]:
    book = Book(path)
    front_matter(book, contents)
    for heading, paragraphs in sections():
        book.chapter(heading, paragraphs)
    book.close()
    return book.bookmarks


def add_bookmarks_and_metadata(path: str, bookmarks: list[tuple[str, int]]) -> None:
    writer = PdfWriter(clone_from=PdfReader(path))
    for heading, page_index in bookmarks:
        writer.add_outline_item(heading, page_index)
    writer.add_metadata({"/Title": TITLE, "/Author": AUTHOR})
    with open(path, "wb") as handle:
        writer.write(handle)


def write_scanned(source: str, destination: str) -> None:
    """Every page as a picture with no text layer, so conversion must OCR it."""
    document = Quartz.CGPDFDocumentCreateWithURL(Quartz.CFURLCreateWithFileSystemPath(
        None, source, Quartz.kCFURLPOSIXPathStyle, False))
    box = Quartz.CGRectMake(0, 0, PAGE_WIDTH, PAGE_HEIGHT)
    context = Quartz.CGPDFContextCreateWithURL(Quartz.CFURLCreateWithFileSystemPath(
        None, destination, Quartz.kCFURLPOSIXPathStyle, False), box, None)
    width, height = int(PAGE_WIDTH * SCAN_SCALE), int(PAGE_HEIGHT * SCAN_SCALE)
    gray = Quartz.CGColorSpaceCreateDeviceGray()

    for index in range(1, Quartz.CGPDFDocumentGetNumberOfPages(document) + 1):
        bitmap = Quartz.CGBitmapContextCreate(
            None, width, height, 8, 0, gray, Quartz.kCGImageAlphaNone)
        Quartz.CGContextSetGrayFillColor(bitmap, 1, 1)
        Quartz.CGContextFillRect(bitmap, Quartz.CGRectMake(0, 0, width, height))
        Quartz.CGContextScaleCTM(bitmap, SCAN_SCALE, SCAN_SCALE)
        Quartz.CGContextDrawPDFPage(bitmap, Quartz.CGPDFDocumentGetPage(document, index))
        Quartz.CGContextBeginPage(context, box)
        Quartz.CGContextDrawImage(context, box, Quartz.CGBitmapContextCreateImage(bitmap))
        Quartz.CGContextEndPage(context)
    Quartz.CGPDFContextClose(context)


if __name__ == "__main__":
    target = "slovak_classic.pdf"
    # Laid out twice: the contents page needs page numbers that only exist
    # once the book has been set.
    first = typeset(target, [(heading, 0) for heading, _ in sections()])
    bookmarks = typeset(target, [(heading, index + 1) for heading, index in first])
    add_bookmarks_and_metadata(target, bookmarks)
    write_scanned(target, "slovak_classic_scanned.pdf")
    print(f"wrote {target} ({len(PdfReader(target).pages)} pages) "
          "and slovak_classic_scanned.pdf")
