from audiobookify.pdf import (PAGES_PER_PART, SCANNED_CHARS_PER_PAGE,
                              _split_at, _split_into_parts, analyse_pages)

TYPESET_PAGE = "word " * 400  # ~2000 characters, a realistic page of prose


def test_typeset_book_is_not_classified_as_scanned():
    analysis = analyse_pages([TYPESET_PAGE] * 10)
    assert not analysis.is_scanned
    assert analysis.page_count == 10
    assert analysis.characters_per_page > SCANNED_CHARS_PER_PAGE


def test_image_only_book_is_classified_as_scanned():
    # A scanner typically leaves nothing but a page number behind.
    assert analyse_pages([str(n) for n in range(1, 21)]).is_scanned


def test_completely_empty_pages_are_classified_as_scanned():
    assert analyse_pages([""] * 5).is_scanned


def test_whitespace_only_pages_do_not_count_as_text():
    assert analyse_pages(["   \n\n  "] * 5).is_scanned


def test_threshold_boundary_is_exclusive_below():
    just_under = ["x" * (SCANNED_CHARS_PER_PAGE - 1)] * 4
    just_over = ["x" * (SCANNED_CHARS_PER_PAGE + 1)] * 4
    assert analyse_pages(just_under).is_scanned
    assert not analyse_pages(just_over).is_scanned


def test_threshold_is_a_mean_so_a_few_blank_pages_do_not_flip_a_text_book():
    pages = [TYPESET_PAGE] * 18 + ["", ""]
    assert not analyse_pages(pages).is_scanned


def test_no_pages_is_not_classified_as_scanned():
    assert not analyse_pages([]).is_scanned


def test_threshold_is_configurable():
    assert analyse_pages(["x" * 50] * 3, threshold=10).is_scanned is False


def test_pages_split_into_parts_when_there_are_no_bookmarks():
    chapters = _split_into_parts([TYPESET_PAGE] * (PAGES_PER_PART * 2 + 3))
    assert [c.title for c in chapters] == ["Part 1", "Part 2", "Part 3"]


def test_empty_pages_do_not_produce_empty_parts():
    assert _split_into_parts(["", "", ""]) == []


def test_bookmarks_become_chapters_with_front_matter_kept():
    pages = [f"page {n}" for n in range(6)]
    chapters = _split_at(pages, [(2, "Opening"), (4, "Closing")])
    assert [c.title for c in chapters] == ["Beginning", "Opening", "Closing"]
    assert chapters[0].text == "page 0\n\npage 1"
    assert chapters[1].text == "page 2\n\npage 3"
    assert chapters[2].text == "page 4\n\npage 5"


def test_bookmark_on_first_page_produces_no_front_matter_chapter():
    chapters = _split_at(["a", "b"], [(0, "Only Chapter")])
    assert [c.title for c in chapters] == ["Only Chapter"]


# --- Slovak OCR repair -------------------------------------------------------
# Vision has no Slovak recogniser, so Slovak scans go through the Czech model,
# which spells ľ ť ď as l' t' d'. That substitution is regular and reversible.

import pytest

from audiobookify.ocr import ocr_languages_for, repair_slovak


def test_slovak_uses_the_czech_recogniser_because_there_is_no_slovak_one():
    assert ocr_languages_for("sk") == ("cs-CZ", "en-US")


def test_english_is_unaffected():
    assert ocr_languages_for("en") == ("en-US",)


@pytest.mark.parametrize("recognised,expected", [
    ("vel'mi", "veľmi"),
    ("byt'", "byť"),
    ("ked'", "keď"),
    ("L'udia", "Ľudia"),
    ("vedl'a svojej", "vedľa svojej"),
])
def test_apostrophe_spelling_is_repaired(recognised, expected):
    assert repair_slovak(recognised) == expected


def test_typographic_apostrophes_are_repaired_too():
    assert repair_slovak("vel’mi") == "veľmi"


def test_repair_leaves_correct_slovak_alone():
    text = "Ľudia hovorili o tom, že vôľa bola veľká."
    assert repair_slovak(text) == text


def test_repair_does_not_touch_other_letters():
    assert repair_slovak("n'a s'o") == "n'a s'o"


# --- non-narrative text ------------------------------------------------------

def test_a_real_pdf_of_clean_prose_survives_the_filter_word_for_word():
    from pathlib import Path

    from audiobookify.pdf import extract_pdf

    fixture = Path(__file__).resolve().parents[2] / "samples" / "fixture_text.pdf"
    book = extract_pdf(str(fixture))
    spoken = " ".join(chapter.text for chapter in book.chapters)
    assert "The lighthouse keeper woke before dawn" in spoken
    assert "he watched the water anyway until the sky turned grey" in spoken


def test_a_header_repeated_on_every_page_never_reaches_the_chapters():
    from audiobookify.narrative import drop_running_lines

    pages = [f"The Long Winter\nPage {n}\nReal prose on page {n}." for n in range(1, 9)]
    chapters = _split_into_parts([
        page for page in drop_running_lines(pages)])
    text = chapters[0].text
    assert "The Long Winter" not in text
    assert "Real prose on page 4." in text


def test_a_slovak_pdf_without_bookmarks_names_its_parts_in_slovak():
    from pathlib import Path
    from audiobookify.pdf import extract_pdf
    fixture = Path(__file__).resolve().parents[2] / "samples" / "slovak_text.pdf"
    book = extract_pdf(str(fixture))
    assert book.language == "sk"
    assert [c.title for c in book.chapters] == ["Časť 1"]


def test_a_classic_pdf_starts_at_the_story_not_the_title_page():
    from pathlib import Path
    from audiobookify.pdf import extract_pdf
    fixture = Path(__file__).resolve().parents[2] / "samples" / "slovak_classic.pdf"
    book = extract_pdf(str(fixture))
    spoken = " ".join(chapter.text for chapter in book.chapters)
    assert [c.title for c in book.chapters] == ["Úvod", "Zakliata hora", "Laktibrada"]
    assert "Zväzok prvý" not in spoken and "Wikizdroj" not in spoken
    assert "Obsah" not in spoken
