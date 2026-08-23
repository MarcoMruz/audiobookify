"""What must never be read aloud, and what must always survive."""

from audiobookify.narrative import (drop_running_lines, is_contents_chapter,
                                    strip_non_narrative)

# --- what survives -----------------------------------------------------------

PROSE = (
    "The rain fell heavily against the glass.\n"
    "John looked outside.\n\n"
    "\"You are late,\" she said.\n"
)


def test_ordinary_prose_and_dialogue_pass_through_untouched():
    assert strip_non_narrative(PROSE) == PROSE.strip()


def test_a_chapter_heading_is_kept_for_listening_flow():
    text = "Chapter 1: The Beginning\n\nThe rain fell heavily."
    assert "Chapter 1: The Beginning" in strip_non_narrative(text)


def test_a_numbered_list_inside_prose_is_not_mistaken_for_a_contents_entry():
    text = ("She wrote out the plan.\n"
            "1. Find the key\n"
            "2. Open the door\n"
            "Then she folded the paper.")
    assert "1. Find the key" in strip_non_narrative(text)


def test_a_sentence_that_merely_mentions_a_year_is_kept():
    text = "In 1926 the house was still standing, and the garden with it."
    assert strip_non_narrative(text) == text


# --- page numbers and running lines ------------------------------------------

def test_a_bare_page_number_on_its_own_line_is_dropped():
    assert strip_non_narrative("The rain fell.\n12\nJohn looked out.") == (
        "The rain fell.\nJohn looked out.")


def test_a_decorated_page_number_is_dropped():
    for line in ("— 12 —", "[12]", "(12)", "Page 12", "Strana 12", "iv"):
        result = strip_non_narrative(f"The rain fell.\n{line}\nJohn looked out.")
        assert result == "The rain fell.\nJohn looked out.", line


def test_an_upper_case_roman_numeral_is_a_chapter_heading_and_survives():
    text = "IV\n\nThe rain fell heavily against the glass."
    assert strip_non_narrative(text) == text


def test_a_word_made_only_of_roman_letters_is_not_a_page_number():
    for word in ("Ill", "ill", "mix", "civil", "vivid"):
        text = f"The rain fell.\n{word}\nJohn looked out."
        assert strip_non_narrative(text) == text, word


def test_a_running_header_with_a_page_number_is_dropped():
    text = "The rain fell.\n48 | The Long Winter\nJohn looked out."
    assert strip_non_narrative(text) == "The rain fell.\nJohn looked out."


def test_a_line_of_prose_that_happens_to_end_in_a_number_is_kept():
    text = "He counted the steps and reached 12."
    assert strip_non_narrative(text) == text


def test_a_header_repeated_on_most_pages_is_dropped_from_all_of_them():
    pages = [f"The Long Winter\nPage {n} of prose here." for n in range(1, 7)]
    cleaned = drop_running_lines(pages)
    assert all("The Long Winter" not in page for page in cleaned)
    assert all("prose here." in page for page in cleaned)


def test_a_line_appearing_on_only_one_page_survives():
    pages = ["Unique opening line\nbody", "Other page\nbody", "Third page\nbody"]
    assert drop_running_lines(pages)[0].startswith("Unique opening line")


def test_running_line_removal_needs_enough_pages_to_be_sure():
    pages = ["Title\nbody one", "Title\nbody two"]
    assert drop_running_lines(pages) == pages


# --- copyright, publisher, legal ---------------------------------------------

def test_a_copyright_notice_is_dropped():
    text = ("The rain fell.\n"
            "© 2026 Books Publishing Inc. All rights reserved.\n"
            "ISBN 978-0-00-000000-0\n"
            "John looked out.")
    assert strip_non_narrative(text) == "The rain fell.\nJohn looked out."


def test_a_slovak_copyright_notice_is_dropped():
    text = ("Pršalo.\nVšetky práva vyhradené.\nPrvé vydanie 2026\nPozrel sa von.")
    assert strip_non_narrative(text) == "Pršalo.\nPozrel sa von."


def test_the_long_reproduction_clause_is_dropped_however_long_it_runs():
    clause = ("No part of this book may be reproduced, stored in a retrieval "
              "system, or transmitted in any form or by any means without the "
              "prior written permission of the publisher.")
    assert strip_non_narrative(f"The rain fell.\n{clause}") == "The rain fell."


# --- footnotes, citations, links ---------------------------------------------

def test_a_footnote_block_is_dropped_and_its_marker_leaves_the_prose():
    text = ("John looked outside.¹\n"
            "¹ Note: this observation occurred on a Tuesday.")
    assert strip_non_narrative(text) == "John looked outside."


def test_a_bracketed_citation_marker_leaves_the_prose():
    assert strip_non_narrative("The rain fell heavily.[12]") == (
        "The rain fell heavily.")


def test_a_bare_web_address_is_dropped_but_the_sentence_around_it_survives():
    text = "The rain fell heavily. https://example.com/source\nJohn looked out."
    assert strip_non_narrative(text) == "The rain fell heavily.\nJohn looked out."


def test_removing_a_link_mid_sentence_leaves_no_gap_before_the_full_stop():
    text = "The notice is at https://example.com/here. John looked out."
    assert strip_non_narrative(text) == "The notice is at. John looked out."


def test_a_line_that_is_nothing_but_a_link_disappears_entirely():
    text = "The rain fell.\nwww.example.com\nJohn looked out."
    assert strip_non_narrative(text) == "The rain fell.\nJohn looked out."


# --- whole contents sections -------------------------------------------------

def test_a_contents_section_is_recognised_by_its_title():
    body = "1. The Beginning\n2. The Middle\n3. The End"
    assert is_contents_chapter("Contents", body)
    assert is_contents_chapter("Obsah", body)


def test_a_contents_section_is_recognised_by_its_shape_alone():
    body = ("The Beginning . . . . . 3\n"
            "The Middle . . . . . . 47\n"
            "The End . . . . . . . 112\n")
    assert is_contents_chapter("Untitled", body)


def test_a_real_chapter_is_never_mistaken_for_a_contents_section():
    assert not is_contents_chapter("Chapter 1", PROSE * 10)


def test_a_chapter_merely_called_contented_is_not_a_contents_section():
    assert not is_contents_chapter("Contented at last", PROSE * 10)


# --- nothing is destroyed ----------------------------------------------------

def test_stripping_everything_leaves_an_empty_string_not_a_crash():
    assert strip_non_narrative("12\n© 2026\nISBN 1234\n") == ""


def test_empty_input_is_empty_output():
    assert strip_non_narrative("") == ""
