import zipfile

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
