"""Build two PDF fixtures with identical, known content:

  fixture_text.pdf     a normal typeset PDF with a real text layer
  fixture_scanned.pdf  the same pages rasterised to images, so the text layer
                       is gone and OCR is the only way in

Having the same ground truth in both lets us measure OCR accuracy exactly.
Run with the CLI prototype's interpreter: ../cli/.venv/bin/python make_samples.py
"""

from __future__ import annotations

import sys

import Quartz
from CoreFoundation import CFURLCreateWithFileSystemPath, kCFURLPOSIXPathStyle

PAGE_WIDTH, PAGE_HEIGHT = 612.0, 792.0
MARGIN = 72.0
LINE_HEIGHT = 22.0
FONT_SIZE = 13.0
#: Matches the render resolution the OCR path uses, so the fixture is a fair
#: stand-in for a real 200 DPI scan.
RENDER_SCALE = 200 / 72

GROUND_TRUTH_LINES = [
    "Chapter One",
    "",
    "The lighthouse keeper woke before dawn, as he had for thirty years.",
    "He climbed the spiral stair, counting each step out of long habit,",
    "and trimmed the wick until the flame stood straight and white.",
    "",
    "Below him the harbour was still dark. Two boats had gone out at",
    "midnight and neither had returned, which was not unusual in March,",
    "but he watched the water anyway until the sky turned grey.",
    "",
    "Chapter Two",
    "",
    "By seven o'clock the wind had dropped to nothing. The keeper made",
    "tea, wrote the night's weather in the log, and noted that the",
    "barometer had risen four points since the previous evening.",
    "",
    "A gull landed on the rail outside the window and stared at him.",
    "He stared back. Neither of them moved for a long time.",
]


def ground_truth() -> str:
    return "\n".join(line for line in GROUND_TRUTH_LINES if line)


def _pdf_context(path: str):
    url = CFURLCreateWithFileSystemPath(None, path, kCFURLPOSIXPathStyle, False)
    box = Quartz.CGRectMake(0, 0, PAGE_WIDTH, PAGE_HEIGHT)
    return Quartz.CGPDFContextCreateWithURL(url, box, None)


def _begin_white_page(context, box) -> None:
    Quartz.CGContextBeginPage(context, box)
    Quartz.CGContextSetRGBFillColor(context, 1, 1, 1, 1)
    Quartz.CGContextFillRect(context, box)
    Quartz.CGContextSetRGBFillColor(context, 0, 0, 0, 1)


def write_text_pdf(path: str) -> None:
    context = _pdf_context(path)
    box = Quartz.CGRectMake(0, 0, PAGE_WIDTH, PAGE_HEIGHT)

    _begin_white_page(context, box)
    Quartz.CGContextSelectFont(
        context, b"Times-Roman", FONT_SIZE, Quartz.kCGEncodingMacRoman
    )
    Quartz.CGContextSetTextDrawingMode(context, Quartz.kCGTextFill)

    y = PAGE_HEIGHT - MARGIN
    for text in GROUND_TRUTH_LINES:
        if y < MARGIN:
            Quartz.CGContextEndPage(context)
            _begin_white_page(context, box)
            Quartz.CGContextSelectFont(
                context, b"Times-Roman", FONT_SIZE, Quartz.kCGEncodingMacRoman
            )
            y = PAGE_HEIGHT - MARGIN
        if text:
            encoded = text.replace("’", "'").encode("mac_roman")
            Quartz.CGContextShowTextAtPoint(context, MARGIN, y, encoded, len(encoded))
        y -= LINE_HEIGHT

    Quartz.CGContextEndPage(context)
    Quartz.CGPDFContextClose(context)


def write_scanned_pdf(source: str, destination: str) -> None:
    url = CFURLCreateWithFileSystemPath(None, source, kCFURLPOSIXPathStyle, False)
    document = Quartz.CGPDFDocumentCreateWithURL(url)
    page_count = Quartz.CGPDFDocumentGetNumberOfPages(document)

    context = _pdf_context(destination)
    box = Quartz.CGRectMake(0, 0, PAGE_WIDTH, PAGE_HEIGHT)
    colour_space = Quartz.CGColorSpaceCreateDeviceRGB()
    width = int(PAGE_WIDTH * RENDER_SCALE)
    height = int(PAGE_HEIGHT * RENDER_SCALE)

    for index in range(1, page_count + 1):
        page = Quartz.CGPDFDocumentGetPage(document, index)
        bitmap = Quartz.CGBitmapContextCreate(
            None, width, height, 8, 0, colour_space, Quartz.kCGImageAlphaNoneSkipLast
        )
        Quartz.CGContextSetRGBFillColor(bitmap, 1, 1, 1, 1)
        Quartz.CGContextFillRect(bitmap, Quartz.CGRectMake(0, 0, width, height))
        Quartz.CGContextScaleCTM(bitmap, RENDER_SCALE, RENDER_SCALE)
        Quartz.CGContextDrawPDFPage(bitmap, page)
        image = Quartz.CGBitmapContextCreateImage(bitmap)

        Quartz.CGContextBeginPage(context, box)
        Quartz.CGContextDrawImage(context, box, image)
        Quartz.CGContextEndPage(context)

    Quartz.CGPDFContextClose(context)


if __name__ == "__main__":
    write_text_pdf("fixture_text.pdf")
    write_scanned_pdf("fixture_text.pdf", "fixture_scanned.pdf")
    with open("fixture_ground_truth.txt", "w", encoding="utf-8") as handle:
        handle.write(ground_truth() + "\n")
    print("wrote fixture_text.pdf, fixture_scanned.pdf, fixture_ground_truth.txt",
          file=sys.stderr)
