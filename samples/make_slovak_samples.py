"""Slovak fixtures: a multi-chapter EPUB, and a text/scanned PDF pair.

The scanned PDF exists to measure what Vision's Czech recogniser actually does
with Slovak, since Vision has no Slovak model. The ground truth deliberately
includes every letter Slovak has and Czech does not (ä ľ ĺ ŕ ô), because those
are exactly where the compromise is expected to show.
"""

from __future__ import annotations

import zipfile

import Quartz
from CoreFoundation import CFURLCreateWithFileSystemPath, kCFURLPOSIXPathStyle

PAGE_WIDTH, PAGE_HEIGHT = 612.0, 792.0
MARGIN, LINE_HEIGHT, FONT_SIZE = 72.0, 22.0, 13.0
RENDER_SCALE = 200 / 72

# Every line below is real Slovak. Lines 1-4 of chapter two are seeded with the
# Slovak-only letters so OCR accuracy on them can be reported separately.
CHAPTERS = [
    ("Prvá kapitola", [
        "Alica začínala byť veľmi unavená z toho, ako sedela vedľa svojej",
        "sestry na brehu rieky a nemala čo robiť. Raz či dvakrát nazrela do",
        "knihy, ktorú čítala jej sestra, ale neboli v nej žiadne obrázky.",
        "",
        "A načo je dobrá kniha, pomyslela si Alica, keď v nej nie sú obrázky",
        "ani rozhovory? Uvažovala teda vo svojej mysli, či potešenie z toho,",
        "že si uplete veniec zo sedmokrások, bude stáť za námahu vstať.",
    ]),
    ("Druhá kapitola", [
        "Ľudia v dedine hovorili o tom celé týždne. Bôľ v jej srdci bol",
        "veľký, no vôľa ešte väčšia. Stĺp pri ceste sa nakláňal a vŕba",
        "šumela nad vodou, kým sa mesiac dvíhal nad kopcami.",
        "",
        "Keď prišla jeseň, vzduch bol chladný a vlhký. Deti sa vracali",
        "domov po tmavých uliciach a v oknách sa rozsvecovali lampy.",
        "Starý mlyn pri rieke už dávno nemlel, ale stále tam stál.",
    ]),
]


def ground_truth() -> str:
    return "\n".join(line for _title, lines in CHAPTERS for line in lines if line)


# ---------------------------------------------------------------- EPUB

def _xhtml(title: str, lines: list[str]) -> str:
    body = "".join(f"<p>{line}</p>" for line in lines if line)
    # Padded so the chapter clears the front-matter length filter.
    filler = "".join(
        f"<p>Text pokračuje ďalej a rozpráva o tom, čo sa stalo potom, "
        f"keď sa všetci vrátili domov a deň sa pomaly končil. Odsek {n}.</p>"
        for n in range(1, 8)
    )
    return (f'<?xml version="1.0" encoding="utf-8"?>\n'
            f'<html xmlns="http://www.w3.org/1999/xhtml"><head><title>{title}</title>'
            f'</head><body><h1>{title}</h1>{body}{filler}</body></html>')


def write_epub(path: str) -> None:
    manifest, spine, nav_items = [], [], []
    for index, (title, _lines) in enumerate(CHAPTERS, start=1):
        manifest.append(f'<item id="c{index}" href="c{index}.xhtml" '
                        f'media-type="application/xhtml+xml"/>')
        spine.append(f'<itemref idref="c{index}"/>')
        nav_items.append(f'<li><a href="c{index}.xhtml">{title}</a></li>')

    opf = f"""<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="id">sk-fixture-1</dc:identifier>
    <dc:title>Alicine dobrodružstvá v krajine zázrakov</dc:title>
    <dc:creator>Lewis Carroll</dc:creator>
    <dc:language>sk</dc:language>
  </metadata>
  <manifest>
    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
    {''.join(manifest)}
  </manifest>
  <spine>{''.join(spine)}</spine>
</package>"""

    nav = ('<?xml version="1.0" encoding="utf-8"?>'
           '<html xmlns="http://www.w3.org/1999/xhtml" '
           'xmlns:epub="http://www.idpf.org/2007/ops"><body>'
           f'<nav epub:type="toc"><ol>{"".join(nav_items)}</ol></nav></body></html>')

    with zipfile.ZipFile(path, "w") as zf:
        zf.writestr("mimetype", "application/epub+zip")
        zf.writestr("META-INF/container.xml",
                    '<?xml version="1.0"?><container version="1.0" '
                    'xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
                    '<rootfiles><rootfile full-path="OEBPS/content.opf" '
                    'media-type="application/oebps-package+xml"/></rootfiles></container>')
        zf.writestr("OEBPS/content.opf", opf)
        zf.writestr("OEBPS/nav.xhtml", nav)
        for index, (title, lines) in enumerate(CHAPTERS, start=1):
            zf.writestr(f"OEBPS/c{index}.xhtml", _xhtml(title, lines))


# ---------------------------------------------------------------- PDF

def _pdf_context(path: str):
    url = CFURLCreateWithFileSystemPath(None, path, kCFURLPOSIXPathStyle, False)
    return Quartz.CGPDFContextCreateWithURL(
        url, Quartz.CGRectMake(0, 0, PAGE_WIDTH, PAGE_HEIGHT), None)


def _begin_page(context, box):
    Quartz.CGContextBeginPage(context, box)
    Quartz.CGContextSetRGBFillColor(context, 1, 1, 1, 1)
    Quartz.CGContextFillRect(context, box)
    Quartz.CGContextSetRGBFillColor(context, 0, 0, 0, 1)
    # Unicode text needs a real font; Core Text is unavailable in this pyobjc
    # build, so the PDF is drawn with the built-in font machinery instead.
    Quartz.CGContextSelectFont(context, b"Helvetica", FONT_SIZE,
                               Quartz.kCGEncodingFontSpecific)


def write_text_pdf(path: str) -> None:
    """Slovak text drawn as glyphs, so the scan fixture has correct diacritics."""
    from AppKit import (NSAttributedString, NSFont, NSFontAttributeName,
                        NSGraphicsContext)

    context = _pdf_context(path)
    box = Quartz.CGRectMake(0, 0, PAGE_WIDTH, PAGE_HEIGHT)
    font = NSFont.fontWithName_size_("Times New Roman", FONT_SIZE) or \
        NSFont.systemFontOfSize_(FONT_SIZE)

    Quartz.CGContextBeginPage(context, box)
    Quartz.CGContextSetRGBFillColor(context, 1, 1, 1, 1)
    Quartz.CGContextFillRect(context, box)

    previous = NSGraphicsContext.currentContext()
    NSGraphicsContext.setCurrentContext_(
        NSGraphicsContext.graphicsContextWithCGContext_flipped_(context, False))

    y = PAGE_HEIGHT - MARGIN
    for _title, lines in CHAPTERS:
        for line in lines:
            if line:
                NSAttributedString.alloc().initWithString_attributes_(
                    line, {NSFontAttributeName: font}
                ).drawAtPoint_((MARGIN, y))
            y -= LINE_HEIGHT
        y -= LINE_HEIGHT

    NSGraphicsContext.setCurrentContext_(previous)
    Quartz.CGContextEndPage(context)
    Quartz.CGPDFContextClose(context)


def write_scanned_pdf(source: str, destination: str) -> None:
    url = CFURLCreateWithFileSystemPath(None, source, kCFURLPOSIXPathStyle, False)
    document = Quartz.CGPDFDocumentCreateWithURL(url)
    context = _pdf_context(destination)
    box = Quartz.CGRectMake(0, 0, PAGE_WIDTH, PAGE_HEIGHT)
    colour_space = Quartz.CGColorSpaceCreateDeviceRGB()
    width, height = int(PAGE_WIDTH * RENDER_SCALE), int(PAGE_HEIGHT * RENDER_SCALE)

    for index in range(1, Quartz.CGPDFDocumentGetNumberOfPages(document) + 1):
        page = Quartz.CGPDFDocumentGetPage(document, index)
        bitmap = Quartz.CGBitmapContextCreate(
            None, width, height, 8, 0, colour_space, Quartz.kCGImageAlphaNoneSkipLast)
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
    write_epub("slovak.epub")
    write_text_pdf("slovak_text.pdf")
    write_scanned_pdf("slovak_text.pdf", "slovak_scanned.pdf")
    with open("slovak_ground_truth.txt", "w", encoding="utf-8") as handle:
        handle.write(ground_truth() + "\n")
    print("wrote slovak.epub, slovak_text.pdf, slovak_scanned.pdf, slovak_ground_truth.txt")
