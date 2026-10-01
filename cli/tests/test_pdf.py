from audiobookify.pdf import (PAGES_PER_PART, SCANNED_CHARS_PER_PAGE, Bookmark,
                              _split_at, _split_into_parts, analyse_pages, chapter_starts)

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


def _mark(page, title, *children):
    return Bookmark(page=page, title=title, children=list(children))


# Shaped like O'Reilly's "Mastering API Architecture": sections nested under
# chapters, chapters under parts, and several sections starting on one page.
MASTERING = [
    _mark(14, "Foreword"),
    _mark(16, "Preface", _mark(16, "Why Did We Write This Book?"), _mark(17, "Who This Book Is For"),
          _mark(18, "What You Will Learn"), _mark(19, "What This Book Is Not")),
    _mark(24, "Introduction", _mark(24, "The Architecture Journey"), _mark(26, "Running Example")),
    _mark(38, "Part I. Designing APIs",
          _mark(40, "Chapter 1. Design APIs", _mark(41, "Introduction to REST"), _mark(43, "RPC")),
          _mark(64, "Chapter 2. Testing APIs", _mark(66, "Test Pyramid"))),
    _mark(90, "Part II. Traffic",
          _mark(92, "Chapter 3. API Gateways"), _mark(124, "Chapter 4. Service Mesh")),
    _mark(160, "Index"),
]


def test_sections_are_not_chapters():
    titles = [title for _page, title, _at in chapter_starts(MASTERING, page_count=170)]
    assert titles == ["Foreword", "Preface", "Introduction", "Chapter 1. Design APIs",
                      "Chapter 2. Testing APIs", "Chapter 3. API Gateways", "Chapter 4. Service Mesh", "Index"]


def test_a_parts_opening_page_belongs_to_its_first_chapter():
    starts = dict((title, page) for page, title, _at in chapter_starts(MASTERING, page_count=170))
    assert starts["Chapter 1. Design APIs"] == 38
    assert starts["Chapter 2. Testing APIs"] == 64


def test_a_book_of_plain_chapters_keeps_them():
    marks = [_mark(0, "One", _mark(1, "A")), _mark(20, "Two"), _mark(40, "Three")]
    assert [start[:2] for start in chapter_starts(marks, page_count=60)] == [(0, "One"), (20, "Two"), (40, "Three")]


def test_one_bookmark_over_the_whole_book_gives_way_to_its_chapters():
    marks = [_mark(0, "The Book", _mark(2, "One"), _mark(30, "Two"))]
    assert [start[:2] for start in chapter_starts(marks, page_count=60)] == [(0, "One"), (30, "Two")]


def test_a_chapter_starting_partway_down_a_page_starts_at_its_heading():
    pages = ["end of the first. Second Chapter it begins here", "and goes on"]
    chapters = _split_at(pages, [(0, "First", 0.0), (0, "Second Chapter", 0.5)])
    assert [c.title for c in chapters] == ["First", "Second Chapter"]
    assert chapters[0].text == "end of the first."
    assert chapters[1].text == "Second Chapter it begins here\n\nand goes on"


def test_a_heading_broken_over_lines_is_still_found():
    pages = ["intro", "the end of one.\nChapter 2.\nTesting\nAPIs and more"]
    chapters = _split_at(pages, [(0, "One", 0.0), (1, "Chapter 2. Testing APIs", 0.3)])
    assert chapters[0].text == "intro\n\nthe end of one."
    assert chapters[1].text.startswith("Chapter 2.")


def test_a_heading_not_on_its_page_starts_at_the_top_of_the_page():
    chapters = _split_at(["a", "b"], [(0, "One", 0.0), (1, "Missing Title", 0.5)])
    assert [c.text for c in chapters] == ["a", "b"]


def test_a_heading_also_named_in_the_prose_is_cut_where_the_bookmark_points():
    page = "Back to the Sea was her book. " + "word " * 40 + "Back to the Sea and the story goes on"
    chapters = _split_at([page], [(0, "One", 0.0), (0, "Back to the Sea", 0.9)])
    assert chapters[1].text.startswith("Back to the Sea and the story")
    assert chapters[0].text.startswith("Back to the Sea was her book.")


def test_a_bookmark_at_the_top_of_its_page_starts_with_the_page():
    chapters = _split_at(["one", "Prologue. The first words"], [(0, "One", 0.0), (1, "First", 0.1)])
    assert chapters[1].text == "Prologue. The first words"


def test_a_second_start_on_a_page_without_its_heading_is_merged():
    chapters = _split_at(["a b c"], [(0, "One", 0.0), (0, "Not Here", 0.5)])
    assert [(c.title, c.text) for c in chapters] == [("One", "a b c")]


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
