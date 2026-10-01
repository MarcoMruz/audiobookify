import zipfile
from pathlib import Path

import pytest

from audiobookify.epub import extract_epub
from audiobookify.errors import DrmProtectedError, NoTextFoundError, UnreadableFileError

CONTAINER = """<?xml version="1.0"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles><rootfile full-path="OEBPS/content.opf"
    media-type="application/oebps-package+xml"/></rootfiles>
</container>"""

OPF = """<?xml version="1.0"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>The Test Book</dc:title>
    <dc:creator>A. Writer</dc:creator>
    <dc:language>sk-SK</dc:language>
  </metadata>
  <manifest>
    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
    <item id="c1" href="c1.xhtml" media-type="application/xhtml+xml"/>
    <item id="c2" href="c2.xhtml" media-type="application/xhtml+xml"/>
    <item id="tiny" href="tiny.xhtml" media-type="application/xhtml+xml"/>
    <item id="cov" href="cover.jpg" media-type="image/jpeg" properties="cover-image"/>
  </manifest>
  <spine>
    <itemref idref="c1"/>
    <itemref idref="tiny"/>
    <itemref idref="c2"/>
  </spine>
</package>"""

NAV = """<html xmlns="http://www.w3.org/1999/xhtml"><body><nav epub:type="toc"
  xmlns:epub="http://www.idpf.org/2007/ops"><ol>
  <li><a href="c1.xhtml">The Arrival</a></li>
  <li><a href="c2.xhtml">The Departure</a></li>
</ol></nav></body></html>"""


def chapter_html(heading: str, body: str) -> str:
    return (
        '<html xmlns="http://www.w3.org/1999/xhtml"><head><title>x</title>'
        "<style>p{color:red}</style></head><body>"
        f"<h1>{heading}</h1><p>{body}</p><p>Second paragraph.</p>"
        "<script>alert(1)</script></body></html>"
    )


@pytest.fixture
def sample_epub(tmp_path):
    path = tmp_path / "book.epub"
    with zipfile.ZipFile(path, "w") as zf:
        zf.writestr("mimetype", "application/epub+zip")
        zf.writestr("META-INF/container.xml", CONTAINER)
        zf.writestr("OEBPS/content.opf", OPF)
        zf.writestr("OEBPS/nav.xhtml", NAV)
        zf.writestr("OEBPS/c1.xhtml", chapter_html("Chapter One", "Alpha. " * 200))
        zf.writestr("OEBPS/c2.xhtml", chapter_html("Chapter Two", "Beta. " * 200))
        zf.writestr("OEBPS/tiny.xhtml", chapter_html("Half Title", "short"))
        zf.writestr("OEBPS/cover.jpg", b"\xff\xd8\xff\xd9")
    return str(path)


def test_metadata_is_read(sample_epub):
    book = extract_epub(sample_epub)
    assert book.title == "The Test Book"
    assert book.author == "A. Writer"


def test_the_genre_comes_from_the_first_subject(tmp_path):
    opf = OPF.replace("<dc:language>", "<dc:subject>FIC009000</dc:subject><dc:subject>Fantasy</dc:subject><dc:language>")
    path = _epub_with(tmp_path, [chapter_html("Chapter One", "Alpha. " * 200)], opf=opf)
    assert extract_epub(path).genre == "Fantasy"


def test_a_book_without_subjects_has_no_genre(sample_epub):
    assert extract_epub(sample_epub).genre is None


def test_declared_language_is_read_from_the_opf(sample_epub):
    assert extract_epub(sample_epub).language == "sk"


def test_chapters_are_in_spine_order_with_nav_titles(sample_epub):
    book = extract_epub(sample_epub)
    assert [c.title for c in book.chapters] == ["The Arrival", "The Departure"]


def test_short_front_matter_is_skipped(sample_epub):
    assert len(extract_epub(sample_epub).chapters) == 2


def test_body_text_is_extracted_and_scripts_stripped(sample_epub):
    first = extract_epub(sample_epub).chapters[0]
    assert "Alpha." in first.text
    assert "Second paragraph." in first.text
    assert "alert(1)" not in first.text
    assert "color:red" not in first.text


def test_block_elements_become_paragraph_breaks(sample_epub):
    assert "\n" in extract_epub(sample_epub).chapters[0].text


def test_cover_is_extracted(sample_epub):
    book = extract_epub(sample_epub)
    assert book.cover == b"\xff\xd8\xff\xd9"
    assert book.cover_mime == "image/jpeg"


def test_drm_protected_epub_is_reported_in_plain_language(tmp_path, sample_epub):
    path = tmp_path / "drm.epub"
    with zipfile.ZipFile(sample_epub) as source, zipfile.ZipFile(path, "w") as target:
        for name in source.namelist():
            target.writestr(name, source.read(name))
        target.writestr("META-INF/encryption.xml", "<encryption/>")

    with pytest.raises(DrmProtectedError) as caught:
        extract_epub(str(path))
    assert "copy-protected" in caught.value.message
    assert caught.value.suggestion


def test_corrupt_file_is_reported_in_plain_language(tmp_path):
    path = tmp_path / "broken.epub"
    path.write_bytes(b"this is not a zip")
    with pytest.raises(UnreadableFileError):
        extract_epub(str(path))


def test_epub_with_no_readable_chapters_raises(tmp_path):
    path = tmp_path / "empty.epub"
    with zipfile.ZipFile(path, "w") as zf:
        zf.writestr("META-INF/container.xml", CONTAINER)
        zf.writestr("OEBPS/content.opf", OPF)
        zf.writestr("OEBPS/nav.xhtml", NAV)
        zf.writestr("OEBPS/c1.xhtml", chapter_html("One", "tiny"))
        zf.writestr("OEBPS/c2.xhtml", chapter_html("Two", "tiny"))
        zf.writestr("OEBPS/tiny.xhtml", chapter_html("Three", "tiny"))
    with pytest.raises(NoTextFoundError):
        extract_epub(str(path))


# --- non-narrative text ------------------------------------------------------

COPYRIGHT_OPF = OPF.replace(
    '<itemref idref="c1"/>',
    '<itemref idref="legal"/>\n    <itemref idref="toc"/>\n    <itemref idref="c1"/>'
).replace(
    '<item id="c1"',
    '<item id="legal" href="legal.xhtml" media-type="application/xhtml+xml"/>\n'
    '    <item id="toc" href="toc.xhtml" media-type="application/xhtml+xml"/>\n'
    '    <item id="c1"'
)

LEGAL_BODY = (
    "© 2026 Books Publishing Inc. All rights reserved. "
    "ISBN 978-0-00-000000-0. "
    "No part of this book may be reproduced, stored in a retrieval system, or "
    "transmitted in any form or by any means, electronic, mechanical, "
    "photocopying, recording or otherwise, without the prior written "
    "permission of the publisher, which is a sentence that exists here only to "
    "push this page over the minimum chapter length so the reader cannot rely "
    "on shortness to throw it away for us, because a page that is merely "
    "short is already handled and would prove nothing about this filter. "
    "Printed in Slovakia. First published 2026 by Books Publishing Inc. "
)

TOC_BODY = "".join(f"<p>{n}. Chapter {n} . . . . . {n * 10}</p>" for n in range(1, 40))


@pytest.fixture
def epub_with_front_matter(tmp_path):
    path = tmp_path / "book.epub"
    body = ("Alpha. " * 200) + "</p><p>48 | The Test Book</p><p>12</p><p>"
    with zipfile.ZipFile(path, "w") as zf:
        zf.writestr("mimetype", "application/epub+zip")
        zf.writestr("META-INF/container.xml", CONTAINER)
        zf.writestr("OEBPS/content.opf", COPYRIGHT_OPF)
        zf.writestr("OEBPS/nav.xhtml", NAV)
        zf.writestr("OEBPS/legal.xhtml", chapter_html("Copyright", LEGAL_BODY))
        zf.writestr("OEBPS/toc.xhtml",
                    '<?xml version="1.0" encoding="utf-8"?>'
                    '<html xmlns="http://www.w3.org/1999/xhtml"><body>'
                    f"<h1>Contents</h1>{TOC_BODY}</body></html>")
        zf.writestr("OEBPS/c1.xhtml", chapter_html("Chapter One", body))
        zf.writestr("OEBPS/c2.xhtml", chapter_html("Chapter Two", "Beta. " * 200))
        zf.writestr("OEBPS/tiny.xhtml", chapter_html("Half Title", "short"))
        zf.writestr("OEBPS/cover.jpg", b"\xff\xd8\xff\xd9")
    return str(path)


def test_a_copyright_page_is_not_a_chapter(epub_with_front_matter):
    book = extract_epub(epub_with_front_matter)
    spoken = " ".join(chapter.text for chapter in book.chapters)
    assert "ISBN" not in spoken
    assert "All rights reserved" not in spoken


def test_a_contents_page_is_not_a_chapter(epub_with_front_matter):
    titles = [c.title for c in extract_epub(epub_with_front_matter).chapters]
    assert "Contents" not in titles


def test_page_numbers_and_running_headers_are_not_read_aloud(epub_with_front_matter):
    spoken = " ".join(c.text for c in extract_epub(epub_with_front_matter).chapters)
    assert "48 | The Test Book" not in spoken
    assert "\n12\n" not in spoken


def test_the_real_chapters_still_arrive_intact(epub_with_front_matter):
    book = extract_epub(epub_with_front_matter)
    assert [c.title for c in book.chapters] == ["The Arrival", "The Departure"]
    assert book.chapters[0].text.count("Alpha.") == 200


# --- what is heard at the start of a chapter, and between paragraphs ---------

def _single_chapter_epub(tmp_path, body_html, nav_label):
    opf = OPF.replace('<itemref idref="tiny"/>', "").replace('<itemref idref="c2"/>', "")
    nav = '<?xml version="1.0" encoding="utf-8"?>' + NAV.replace("The Arrival", nav_label)
    path = tmp_path / "single.epub"
    with zipfile.ZipFile(path, "w") as zf:
        zf.writestr("mimetype", "application/epub+zip")
        zf.writestr("META-INF/container.xml", CONTAINER)
        zf.writestr("OEBPS/content.opf", opf)
        zf.writestr("OEBPS/nav.xhtml", nav)
        zf.writestr("OEBPS/c1.xhtml",
                    '<?xml version="1.0" encoding="utf-8"?>'
                    '<html xmlns="http://www.w3.org/1999/xhtml"><body>'
                    f"{body_html}</body></html>")
    return str(path)


def test_the_chapter_heading_is_not_read_again_after_it_is_announced(tmp_path):
    path = _single_chapter_epub(
        tmp_path, "<h2>Prvá kapitola</h2><p>" + "Alica sedela pri rieke. " * 40 + "</p>",
        "Prvá kapitola")
    chapter = extract_epub(path).chapters[0]
    assert chapter.title == "Prvá kapitola"
    assert chapter.text.startswith("Alica sedela")


def test_epub_paragraphs_are_separated_and_source_line_wraps_are_joined(tmp_path):
    body = ("<p>Alica sedela vedľa svojej\nsestry na brehu rieky.</p>\n"
            "<p>" + "Nemala čo robiť. " * 40 + "</p>")
    chapter = extract_epub(_single_chapter_epub(tmp_path, body, "Kapitola")).chapters[0]
    assert chapter.text.startswith(
        "Alica sedela vedľa svojej sestry na brehu rieky.\n\nNemala čo robiť.")


def test_text_after_a_script_or_navigation_block_is_read():
    from audiobookify.htmltext import document_text
    text, _ = document_text(b"<html><body><p>Before <script>x()</script>after the script."
                            b" <nav>skip</nav>And after the navigation.</p></body></html>")
    assert "after the script." in text and "And after the navigation." in text
    assert "x()" not in text and "skip" not in text


def test_a_document_without_a_charset_is_read_as_utf8():
    from audiobookify.htmltext import document_text
    text, _ = document_text("<html><body><p>Prvý odsek, ľudia a vôľa.</p></body></html>".encode())
    assert text == "Prvý odsek, ľudia a vôľa."


def test_a_declared_charset_is_still_honoured():
    from audiobookify.htmltext import document_text
    raw = ('<html><head><meta charset="windows-1250"></head><body><p>Ľudia</p></body></html>'
           .encode("windows-1250"))
    assert document_text(raw)[0] == "Ľudia"


# --- final review of the Swift port ---------------------------------------------

def test_a_utf16_document_is_read():
    from audiobookify.htmltext import document_text
    raw = "<html><body><p>Prvý odsek, ľudia a vôľa.</p></body></html>".encode("utf-16")
    assert document_text(raw)[0] == "Prvý odsek, ľudia a vôľa."


def test_text_nested_very_deep_is_read_to_the_end():
    from audiobookify.htmltext import document_text
    raw = ("<html><body>" + "".join(f"<font size=2>Riadok {n}.<br>" for n in range(400))
           + "</body></html>").encode()
    assert "Riadok 399." in document_text(raw)[0]


def test_decomposed_letters_read_as_their_composed_form():
    from audiobookify.htmltext import document_text
    import unicodedata
    raw = unicodedata.normalize("NFD", "<html><body><p>Ľudia, atď. Vôľa.</p></body></html>").encode()
    assert document_text(raw)[0] == unicodedata.normalize("NFC", "Ľudia, atď. Vôľa.")


def _epub_with(tmp_path, chapters, opf=OPF):
    path = tmp_path / "book.epub"
    items = "".join(f'<item id="c{i}" href="c{i}.xhtml" media-type="application/xhtml+xml"/>'
                    for i in range(len(chapters)))
    spine = "".join(f'<itemref idref="c{i}"/>' for i in range(len(chapters)))
    opf = opf.split("<manifest>")[0] + f"<manifest>{items}</manifest><spine>{spine}</spine></package>"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("META-INF/container.xml", CONTAINER)
        zf.writestr("OEBPS/content.opf", opf)
        for i, body in enumerate(chapters):
            zf.writestr(f"OEBPS/c{i}.xhtml", body)
    return str(path)


def test_an_empty_chapter_file_is_skipped_not_a_crash(tmp_path):
    path = _epub_with(tmp_path, ["", chapter_html("Chapter One", "Alpha. " * 200)])
    assert len(extract_epub(path).chapters) == 1


def test_a_damaged_chapter_is_a_plain_error_not_a_crash(tmp_path):
    path = _epub_with(tmp_path, [chapter_html("Chapter One", "Alpha. " * 200)])
    data = bytearray(Path(path).read_bytes())
    marker = data.find(b"c0.xhtml", data.find(b"c0.xhtml") + 1)   # the entry's local header
    start = data.find(b"c0.xhtml") + len("OEBPS/c0.xhtml") + 10
    for i in range(start, start + 40):
        data[i] ^= 0xFF
    Path(path).write_bytes(bytes(data))
    with pytest.raises(UnreadableFileError):
        extract_epub(path)
