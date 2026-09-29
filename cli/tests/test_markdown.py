import pytest

from audiobookify.errors import NoTextFoundError
from audiobookify.markdown import (chapter_level, extract_markdown,
                                   split_front_matter)
from audiobookify.htmltext import parse_fragment

PARAGRAPH = ("This is a reasonably long paragraph of ordinary prose that exists "
             "so the section clears the minimum length and counts as a real "
             "chapter rather than a stray heading with nothing underneath it. "
             "It runs to a few sentences so no threshold can swallow it by "
             "accident, which is exactly the mistake a shorter fixture hid. ")


def write(tmp_path, text, name="book.md"):
    path = tmp_path / name
    path.write_text(text, encoding="utf-8")
    return str(path)


# --- front matter ------------------------------------------------------------

def test_front_matter_is_read_and_not_spoken(tmp_path):
    book = extract_markdown(write(tmp_path, (
        "---\ntitle: The Quiet House\nauthor: Jane Doe\n---\n\n"
        f"# One\n\n{PARAGRAPH}\n\n# Two\n\n{PARAGRAPH}\n")))
    assert book.title == "The Quiet House"
    assert book.author == "Jane Doe"
    assert "title:" not in " ".join(c.text for c in book.chapters)


def test_front_matter_language_is_honoured(tmp_path):
    book = extract_markdown(write(tmp_path, (
        "---\nlanguage: sk\n---\n\n"
        f"# One\n\n{PARAGRAPH}\n\n# Two\n\n{PARAGRAPH}\n")))
    assert book.language == "sk"


def test_plus_fence_front_matter_is_supported(tmp_path):
    metadata, body = split_front_matter("+++\ntitle: X\n+++\n\nBody")
    assert metadata["title"] == "X"
    assert body.strip() == "Body"


def test_an_unterminated_fence_is_treated_as_content(tmp_path):
    metadata, body = split_front_matter("---\nnot really front matter\n\nBody")
    assert metadata == {}
    assert "Body" in body


def test_a_horizontal_rule_is_not_mistaken_for_front_matter(tmp_path):
    metadata, body = split_front_matter("Some text\n\n---\n\nMore text")
    assert metadata == {}
    assert body.startswith("Some text")


# --- chapters ----------------------------------------------------------------

def test_top_level_headings_become_chapters(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# First\n\n{PARAGRAPH}\n\n# Second\n\n{PARAGRAPH}\n")))
    assert [c.title for c in book.chapters] == ["First", "Second"]


def test_a_single_h1_is_the_title_and_h2s_are_chapters(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# The Book\n\n## First\n\n{PARAGRAPH}\n\n## Second\n\n{PARAGRAPH}\n")))
    assert book.title == "The Book"
    assert [c.title for c in book.chapters] == ["First", "Second"]


def test_a_document_with_no_headings_is_one_chapter(tmp_path):
    book = extract_markdown(write(tmp_path, PARAGRAPH * 2))
    assert len(book.chapters) == 1
    assert PARAGRAPH.strip()[:40] in book.chapters[0].text


def test_a_heading_with_almost_nothing_under_it_joins_the_section_above(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# Real Chapter\n\n{PARAGRAPH}\n\n# Stub\n\nshort\n")))
    # "short" is well under the threshold, so it is not a chapter of its own.
    assert [c.title for c in book.chapters] == ["Real Chapter"]
    assert "short" in book.chapters[0].text


def test_content_before_the_first_heading_is_kept(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"{PARAGRAPH}\n\n# One\n\n{PARAGRAPH}\n\n# Two\n\n{PARAGRAPH}\n")))
    assert book.chapters[0].title == "Beginning"


def test_the_filename_is_the_last_resort_title(tmp_path):
    book = extract_markdown(write(tmp_path, PARAGRAPH * 2, name="my-notes.md"))
    assert book.title == "my-notes"


@pytest.mark.parametrize("markup,expected", [
    ("<div><h1>a</h1><h1>b</h1></div>", 1),
    ("<div><h1>a</h1><h2>b</h2><h2>c</h2></div>", 2),
    ("<div><h1>a</h1><p>x</p></div>", 0),
    ("<div><p>x</p></div>", 0),
])
def test_chapter_level_heuristic(markup, expected):
    assert chapter_level(parse_fragment(markup)) == expected


# --- things that would sound wrong read aloud --------------------------------

def test_code_blocks_are_not_read_aloud(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# One\n\n{PARAGRAPH}\n\n"
        "```python\nfor i in range(10):\n    print(i)\n```\n\n"
        f"# Two\n\n{PARAGRAPH}\n")))
    spoken = " ".join(c.text for c in book.chapters)
    assert "range(10)" not in spoken
    assert "print" not in spoken


def test_link_text_is_read_but_the_url_is_not(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# One\n\n{PARAGRAPH} See [the full report](https://example.com/a/b).\n\n"
        f"# Two\n\n{PARAGRAPH}\n")))
    spoken = " ".join(c.text for c in book.chapters)
    assert "the full report" in spoken
    assert "example.com" not in spoken
    assert "https" not in spoken


def test_images_contribute_nothing(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# One\n\n![a photograph of a lighthouse](pic.png)\n\n{PARAGRAPH}\n\n"
        f"# Two\n\n{PARAGRAPH}\n")))
    spoken = " ".join(c.text for c in book.chapters)
    assert "pic.png" not in spoken


def test_emphasis_markers_are_not_spoken(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# One\n\nShe was **absolutely** certain and *quite* calm. {PARAGRAPH}\n\n"
        f"# Two\n\n{PARAGRAPH}\n")))
    spoken = " ".join(c.text for c in book.chapters)
    assert "absolutely" in spoken and "quite" in spoken
    assert "**" not in spoken and "*quite*" not in spoken


def test_list_bullets_are_not_spoken_but_items_are(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# One\n\n- first item\n- second item\n\n{PARAGRAPH}\n\n"
        f"# Two\n\n{PARAGRAPH}\n")))
    spoken = book.chapters[0].text
    assert "first item" in spoken and "second item" in spoken
    assert "- first" not in spoken


def test_list_items_do_not_run_together(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# One\n\n- alpha\n- beta\n\n{PARAGRAPH}\n\n# Two\n\n{PARAGRAPH}\n")))
    assert "alphabeta" not in book.chapters[0].text.replace(" ", "")


def test_blockquote_text_is_kept(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# One\n\n> a remembered line\n\n{PARAGRAPH}\n\n# Two\n\n{PARAGRAPH}\n")))
    assert "a remembered line" in book.chapters[0].text


def test_table_cells_do_not_run_together(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# One\n\n| a | b |\n|---|---|\n| one | two |\n\n{PARAGRAPH}\n\n"
        f"# Two\n\n{PARAGRAPH}\n")))
    assert "onetwo" not in book.chapters[0].text.replace(" ", "")


# --- failure modes -----------------------------------------------------------

def test_an_empty_file_is_reported_in_plain_language(tmp_path):
    with pytest.raises(NoTextFoundError) as caught:
        extract_markdown(write(tmp_path, "   \n\n  \n"))
    assert caught.value.message and caught.value.suggestion


def test_a_file_of_only_a_code_block_has_nothing_to_read(tmp_path):
    with pytest.raises(NoTextFoundError):
        extract_markdown(write(tmp_path, "```\nsome code\n```\n"))


def test_invalid_bytes_do_not_crash(tmp_path):
    path = tmp_path / "odd.md"
    path.write_bytes(b"# Title\n\n\xff\xfe not valid utf-8 " + PARAGRAPH.encode())
    assert extract_markdown(str(path)).chapters


def test_slovak_markdown_is_detected(tmp_path):
    slovak = ("Ľudia v dedine hovorili o tom celé týždne. Bôľ v jej srdci bol "
              "veľký, no vôľa ešte väčšia. Stĺp pri ceste sa nakláňal a vŕba "
              "šumela nad vodou, kým sa mesiac dvíhal nad kopcami. ")
    book = extract_markdown(write(tmp_path, (
        f"# Prvá\n\n{slovak}\n\n# Druhá\n\n{slovak}\n")))
    assert book.language == "sk"


def test_a_deliberately_short_section_is_still_its_own_chapter(tmp_path):
    """A ~190 character section is a real chapter someone wrote, not a stub.
    An earlier threshold of 200 silently merged it into the chapter before."""
    short = ("A brief chapter, but a real one that the author meant to stand "
             "on its own, running to roughly a hundred and ninety characters "
             "of ordinary prose in total here.")
    assert 150 < len(short) < 200
    book = extract_markdown(write(tmp_path, (
        f"# One\n\n{PARAGRAPH}\n\n# Two\n\n{short}\n")))
    assert [c.title for c in book.chapters] == ["One", "Two"]


# --- non-narrative text ------------------------------------------------------

def test_page_numbers_and_copyright_lines_are_not_read_aloud(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# One\n\n{PARAGRAPH}\n\n12\n\n"
        "© 2026 Books Publishing Inc. All rights reserved.\n\n"
        f"# Two\n\n{PARAGRAPH}\n")))
    spoken = " ".join(c.text for c in book.chapters)
    assert "rights reserved" not in spoken
    assert PARAGRAPH.strip() in spoken


def test_a_contents_section_is_not_read_aloud(tmp_path):
    book = extract_markdown(write(tmp_path, (
        "# Contents\n\n1. One\n2. Two\n3. Three\n4. Four\n5. Five\n\n"
        f"# One\n\n{PARAGRAPH}\n\n# Two\n\n{PARAGRAPH}\n")))
    assert [c.title for c in book.chapters] == ["One", "Two"]


def test_a_web_address_is_dropped_and_its_sentence_survives(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# One\n\n{PARAGRAPH} See <https://example.com/source> for more.\n\n"
        f"# Two\n\n{PARAGRAPH}\n")))
    spoken = " ".join(c.text for c in book.chapters)
    assert "example.com" not in spoken
    assert "for more." in spoken


# --- paragraphs --------------------------------------------------------------

def test_paragraphs_stay_apart_so_the_reading_can_pause_between_them(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# One\n\nFirst paragraph here.\n\nSecond paragraph here.\n\n{PARAGRAPH}\n\n"
        f"# Two\n\n{PARAGRAPH}\n")))
    assert "First paragraph here.\n\nSecond paragraph here." in book.chapters[0].text


def test_a_line_wrapped_in_the_source_is_one_line_when_read(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# One\n\nThe road ran beside\nthe river all morning.\n\n{PARAGRAPH}\n\n"
        f"# Two\n\n{PARAGRAPH}\n")))
    assert "The road ran beside the river all morning." in book.chapters[0].text


def test_text_right_after_a_line_break_starts_a_new_line():
    from audiobookify.htmltext import document_text
    text, _ = document_text("<html><body><p>Line a<br/>\nLine b<br/>\nLine c</p></body></html>")
    assert text == "Line a\nLine b\nLine c"


def test_text_after_a_paragraph_is_not_glued_to_it():
    from audiobookify.htmltext import document_text
    text, _ = document_text("<html><body><p>End of p</p>stray tail<p>Next</p></body></html>")
    assert "End of pstray" not in text


@pytest.mark.parametrize("markup", [
    "<pre>verse one\nverse two</pre>\n<p>Next para.</p>",
    "<dl><dt>Term</dt><dd>Meaning here.</dd></dl><p>Next para.</p>",
    "<figure><figcaption>Caption</figcaption></figure><p>Next para.</p>",
])
def test_block_elements_end_their_paragraph(markup):
    from audiobookify.htmltext import document_text
    text, _ = document_text(f"<html><body>{markup}</body></html>")
    assert "\n\nNext para." in text


def test_text_directly_inside_a_block_is_not_glued_to_the_next_block():
    from audiobookify.htmltext import document_text
    text, _ = document_text("<html><body><div>Intro text<p>Para</p></div></body></html>")
    assert text == "Intro text\n\nPara"


def test_a_heading_with_a_line_break_is_one_line_as_a_title():
    from audiobookify.htmltext import document_text
    _, heading = document_text(
        "<html><body><h1>CHAPTER I.<br/>Down the Rabbit-Hole</h1><p>x</p></body></html>")
    assert heading == "CHAPTER I. Down the Rabbit-Hole"


def test_the_rest_of_a_sentence_after_an_inline_image_is_read(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# One\n\nBefore the map ![map](map.png) and after it the sentence goes on.\n\n"
        f"{PARAGRAPH}\n\n# Two\n\n{PARAGRAPH}\n")))
    assert "and after it the sentence goes on." in book.chapters[0].text


def test_an_html_comment_between_chapters_is_skipped_not_a_crash(tmp_path):
    book = extract_markdown(write(tmp_path, (
        f"# One\n\n{PARAGRAPH}\n\n<!-- a note to myself -->\n\n# Two\n\n{PARAGRAPH}\n")))
    assert [c.title for c in book.chapters] == ["One", "Two"]


def test_decomposed_markdown_reads_as_composed(tmp_path):
    import unicodedata
    text = f"# Prvá\n\nĽudia v dedine, atď. Vôľa bola veľká a {PARAGRAPH}\n\n# Druhá\n\n{PARAGRAPH}\n"
    book = extract_markdown(write(tmp_path, unicodedata.normalize("NFD", text)))
    assert book.chapters[0].title == "Prvá"
    assert unicodedata.is_normalized("NFC", book.chapters[0].text)
