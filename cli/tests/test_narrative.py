"""What must never be read aloud, and what must always survive."""
import pytest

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
    assert strip_non_narrative("12\n© 2026\nISBN 978-0-00-000000-0\n") == ""


def test_empty_input_is_empty_output():
    assert strip_non_narrative("") == ""


# --- the heading the reader already announced --------------------------------

from audiobookify.book import Chapter
from audiobookify.narrative import clean_chapters, drop_repeated_title


def test_a_heading_that_repeats_the_announced_title_is_not_read_twice():
    text = "Prvá kapitola\n\nAlica začínala byť veľmi unavená."
    assert drop_repeated_title("Prvá kapitola", text) == "Alica začínala byť veľmi unavená."


def test_a_heading_split_over_two_lines_still_counts_as_the_title():
    text = "CHAPTER I.\nDown the Rabbit-Hole\n\nAlice was beginning to get very tired."
    assert (drop_repeated_title("CHAPTER I. Down the Rabbit-Hole", text)
            == "Alice was beginning to get very tired.")


def test_the_title_match_ignores_case_and_punctuation():
    text = "Chapter One:\n\nThe rain fell."
    assert drop_repeated_title("CHAPTER ONE", text) == "The rain fell."


def test_a_first_line_that_only_starts_like_the_title_is_kept():
    text = "Chapter One was the hardest to write, she said.\n\nThe rain fell."
    assert drop_repeated_title("Chapter One", text) == text


def test_a_heading_that_prints_only_the_start_of_the_title_is_dropped_too():
    text = "I.\n\nTo Sherlock Holmes she is always the woman."
    assert (drop_repeated_title("I. A SCANDAL IN BOHEMIA", text)
            == "To Sherlock Holmes she is always the woman.")


def test_the_title_is_found_after_what_the_filter_removes():
    text = GUTENBERG_HEADER + "Alice's Adventures in Wonderland\n\nby Lewis Carroll"
    assert (clean_chapters([Chapter("Alice's Adventures in Wonderland", text)])[0].text
            == "by Lewis Carroll")


def test_a_title_that_appears_later_in_the_text_is_left_alone():
    text = "The rain fell.\n\nPrvá kapitola\n\nMore rain."
    assert drop_repeated_title("Prvá kapitola", text) == text


# --- Project Gutenberg's wrapper ---------------------------------------------

GUTENBERG_HEADER = (
    "The Project Gutenberg eBook of Alice's Adventures in Wonderland\n\n"
    "This eBook is for the use of anyone anywhere in the United States.\n\n"
    "Release date: June 27, 2008 [eBook #11]\n\n"
    "*** START OF THE PROJECT GUTENBERG EBOOK ALICE'S ADVENTURES IN WONDERLAND ***\n\n"
)


def test_the_gutenberg_header_is_not_read_aloud():
    text = GUTENBERG_HEADER + "Alice was beginning to get very tired."
    assert strip_non_narrative(text) == "Alice was beginning to get very tired."


def test_the_gutenberg_licence_after_the_end_marker_is_not_read_aloud():
    text = ("and the happy summer days.\n\nTHE END\n\n"
            "*** END OF THE PROJECT GUTENBERG EBOOK ALICE'S ADVENTURES IN WONDERLAND ***\n\n"
            "Updated editions will replace the previous one.")
    assert strip_non_narrative(text) == "and the happy summer days.\n\nTHE END"


def test_a_section_that_is_only_the_licence_comes_back_empty():
    text = ("*** END OF THE PROJECT GUTENBERG EBOOK SHERLOCK HOLMES ***\n\n"
            "Updated editions will replace the previous one.")
    assert strip_non_narrative(text) == ""


def test_prose_that_mentions_project_gutenberg_is_kept():
    text = "She found the book on Project Gutenberg and read it twice."
    assert strip_non_narrative(text) == text


# --- paragraphs --------------------------------------------------------------

def test_contents_entries_separated_by_blank_lines_are_still_recognised():
    text = ("The rain fell.\n\n"
            "12\n\n"
            "1. The Beginning\n\n"
            "2. The Middle\n\n"
            "The rain stopped.")
    kept = strip_non_narrative(text)
    assert "The Beginning" not in kept and "The Middle" not in kept
    assert "The rain stopped." in kept


@pytest.mark.parametrize("title, text", [
    ("It Was a Dark and Stormy Night",
     "It was a dark and stormy\nnight; the rain fell in torrents."),
    ("Down the Rabbit-Hole", "Down the\nrabbit-hole went Alice, never once considering."),
    ("Yes, Minister", "Yes.\n\nHe walked in."),
    ("The End of the Affair", "The end.\n\nOr so."),
    ("I Am Legend", "I\nwas born in a small town."),
    ("Part 1", "Part\nof the problem was the rain."),
    ("A potom", "A\n\npotom nič."),
    ("Mild Weather", "Mild.\n\nThe sun came out."),
    ("Did It Rain", "Did.\n\nShe said so."),
    ("Civil War", "Civil.\n\nHe was civil."),
    ("MIX IT UP", "MIX.\n\nThen."),
    ("CD Player", "CD.\n\nShe played it."),
])
def test_prose_that_only_starts_like_the_title_is_never_dropped(title, text):
    assert drop_repeated_title(title, text) == text


def test_a_numbered_heading_that_is_the_start_of_the_title_is_dropped():
    text = "Kapitola 3\n\nRáno pršalo."
    assert drop_repeated_title("Kapitola 3: Dážď", text) == "Ráno pršalo."


def test_an_ordinary_sentence_containing_a_legal_phrase_is_kept():
    text = "There was no part of this house she had not explored. She knew it well."
    assert strip_non_narrative(text) == text


def test_a_long_slovak_sentence_mentioning_printing_is_kept():
    text = ("Noviny boli vytlačené v noci a ráno ich už roznášali po celom meste, "
            "od námestia až po posledné domy pri rieke, kde bývala stará Mária.")
    assert strip_non_narrative(text) == text


def test_prose_on_the_same_line_after_the_gutenberg_start_marker_is_kept():
    text = "*** START OF THE PROJECT GUTENBERG EBOOK ALICE *** Alice was tired."
    assert strip_non_narrative(text) == "Alice was tired."


@pytest.mark.parametrize("sentence", [
    "She said all rights reserved were hers, and laughed at the lawyer.",
    "The ISBN of the book she wanted was lost, so she left the shop empty-handed.",
    "He wrote the ISBN 9780 on a card and smiled at her.",
    "Over the long and quarrelsome years since the old mill burned down by the river, "
    "the family had kept for themselves all rights reserved.",
])
def test_a_sentence_mentioning_rights_or_an_isbn_is_kept(sentence):
    assert strip_non_narrative(f"{sentence}\n\nNext.") == f"{sentence}\n\nNext."


def test_a_short_isbn_line_is_still_dropped():
    assert strip_non_narrative("ISBN 978-0-00-000000-0\n\nThe rain fell.") == "The rain fell."


# --- title pages, imprints, contents ------------------------------------------

from audiobookify.narrative import book_matter, is_contents_page

PROSE_PAGE = "\n".join(
    ["Starý mlyn pri rieke už dávno nemlel, ale stále tam stál a pripomínal časy."] * 12)
POEM_PAGE = "\n".join(["Či modrajú sa ešte hory,", "a šumí les ako kedysi,"] * 6)
TITLE_PAGE = "Pavol Dobšinský\nProstonárodné slovenské povesti\nZväzok prvý"
IMPRINT_PAGE = ("Pavol Dobšinský: Prostonárodné slovenské povesti\n"
                "Prvé vydanie: Levoča 1858\n"
                "Text je voľným dielom. Zdroj: Slovenský Wikizdroj\n"
                "Sadzba: Audiobookify, testovacie vydanie")
BACK_IMPRINT = ("Pavol Dobšinský\nProstonárodné slovenské povesti\n"
                "Vydalo vydavateľstvo Tatran, Bratislava 1973\nISBN 80-222-0000-0")
CONTENTS_DOTS = "Obsah\nÚvod . . . . . . . 4\nZakliata hora . . . . . . . 10\nLaktibrada . . . 20"
CONTENTS_PLAIN = "Obsah\nÚvod 4\nZakliata hora 10\nLaktibrada 20\nDoslov 31"


def test_the_title_page_and_imprint_before_the_story_are_skipped():
    pages = [TITLE_PAGE, IMPRINT_PAGE, CONTENTS_DOTS, PROSE_PAGE, PROSE_PAGE]
    assert book_matter(pages) == [True, True, True, False, False]


def test_a_contents_page_is_skipped_at_the_back_of_the_book_too():
    pages = [PROSE_PAGE, PROSE_PAGE, CONTENTS_PLAIN]
    assert book_matter(pages) == [False, False, True]


def test_the_imprint_at_the_back_of_the_book_is_skipped():
    assert book_matter([PROSE_PAGE, BACK_IMPRINT]) == [False, True]


@pytest.mark.parametrize("page", [CONTENTS_DOTS, CONTENTS_PLAIN])
def test_contents_pages_are_recognised_with_or_without_dot_leaders(page):
    assert is_contents_page(page)


def test_a_page_of_prose_is_never_a_contents_page():
    assert not is_contents_page(PROSE_PAGE)


def test_a_poetry_book_keeps_all_its_poems():
    pages = [TITLE_PAGE, IMPRINT_PAGE, PROSE_PAGE, POEM_PAGE, POEM_PAGE, POEM_PAGE]
    assert book_matter(pages) == [True, True, False, False, False, False]


def test_without_an_imprint_a_short_first_page_is_read_since_it_may_be_a_poem():
    pages = [TITLE_PAGE, POEM_PAGE, POEM_PAGE]
    assert book_matter(pages) == [False, False, False]


def test_a_short_page_deep_inside_the_book_is_kept():
    pages = [PROSE_PAGE] * 12 + [TITLE_PAGE] + [PROSE_PAGE]
    assert not any(book_matter(pages))



# Real text that a looser rule once dropped. Every one of these must be read.

def wrapped(text, width=70):
    import textwrap
    return "\n".join(textwrap.wrap(text, width))


OPENER = "PRVÁ KAPITOLA\n\n" + wrapped(
    "Ráno bolo chladné a hmla ležala nad riekou. Starý mlynár vyšiel pred dom, "
    "pozrel na oblohu a povedal si, že dnes bude pekne.")
PREFACE = "Úvodom\n\n" + wrapped(
    "Táto kniha vznikla z rozprávania mojej starej matky, ktorá ich vedela "
    "stovky a rozprávala ich každý večer pri peci.")
DIALOGUE_PROLOGUE = "\n".join(["— Kto je tam?", "— Ja.", "— A kto si ty?",
                                "— Tvoj brat.", "— Nemám brata."] * 5)


@pytest.mark.parametrize("last_page", [
    "Ráno sa vydal na cestu domov a už sa nikdy neobzrel.\n\nKONIEC",
    "Stlačil kľučku, vyšiel von a zavrel za sebou dvere.\n\nKONIEC",
    "And so, years later, his letters were finally published.\n\nTHE END",
    "Zdrojom jeho sily bola vždy len ona.",
    "Prameň\n\nZ hôr tečie zdroj\na šumí v tichu",
])
def test_the_short_last_page_of_a_story_is_read(last_page):
    assert book_matter([TITLE_PAGE, PROSE_PAGE, PROSE_PAGE, last_page])[-1] is False


@pytest.mark.parametrize("page", [OPENER, PREFACE])
def test_a_short_first_page_of_real_text_is_read(page):
    assert book_matter([TITLE_PAGE, IMPRINT_PAGE, page, PROSE_PAGE]) == [True, True, False, False]


def test_poems_before_a_later_foreword_are_all_read():
    pages = [TITLE_PAGE, IMPRINT_PAGE, POEM_PAGE, POEM_PAGE, POEM_PAGE, PROSE_PAGE]
    assert book_matter(pages) == [True, True, False, False, False, False]


def test_a_short_dialogue_prologue_is_read():
    assert book_matter([DIALOGUE_PROLOGUE, PROSE_PAGE, PROSE_PAGE]) == [False, False, False]


@pytest.mark.parametrize("page", [
    "\n".join(f"V roku {year} sa narodil ďalší syn a rodina sa presťahovala do {year}"
               for year in (1815, 1820, 1831, 1840, 1848, 1852)),
    "Halušky\n\nzemiaky 1000\nhladká múka 300\nsoľ 5\nbryndza 250\nslanina 100",
    "— Koľko máš rokov?\n— Mám 12\n— A kedy prídeš?\n— O 5\n— A ktorý je rok?\n— Je 1848",
    "Obsah\n\n" + wrapped(
        "Obsah listu ho prekvapil. Písal, že príde o 5 hodín ráno a zostane "
        "do 12 hodiny. Nikto nevedel prečo. Mlynár len pokrútil hlavou a šiel "
        "späť do mlyna, kde ho čakala práca na celý deň a noc."),
])
def test_text_whose_lines_end_in_numbers_is_not_a_contents_page(page):
    assert not is_contents_page(page)


def test_a_contents_list_without_page_numbers_after_a_title_is_skipped():
    section = ("The Adventures of Sherlock Holmes\n\nby Arthur Conan Doyle\n\nContents\n\n"
               "I.\nA Scandal in Bohemia\n\nII.\nThe Red-Headed League\n\n"
               "III.\nA Case of Identity\n\nIV.\nThe Boscombe Valley Mystery")
    assert book_matter([section, PROSE_PAGE, PROSE_PAGE]) == [True, False, False]


def test_a_scanned_contents_page_is_recognised_as_ocr_reads_it():
    ocr = ("Obsah\nÚvod ...........\n**.. ..\n4\nZakliata hora..............................\n"
           "10\nLaktibrada..............................\n20")
    assert is_contents_page(ocr)


# --- second review: more real text that must be read, more furniture that must not

UNPUNCTUATED_POEM = "Ticho\n\nnoc sa znáša\nhviezdy nad horami\nvietor v lístí spieva\nja som tu sám s vami"


def test_unpunctuated_poems_after_the_imprint_are_read():
    pages = [TITLE_PAGE, IMPRINT_PAGE, UNPUNCTUATED_POEM, UNPUNCTUATED_POEM, PROSE_PAGE]
    assert book_matter(pages) == [True, True, False, False, False]


def test_a_last_page_whose_lines_start_with_imprint_words_is_read():
    last = ("dlho sa díval na zažltnutý list. Potom vstal, vzal zo stola\n"
            "obálku a vložil ju do vrecka kabáta.\n"
            "— Zajtra to pôjde do tlače, — povedal redaktor.\n"
            "Vydal sa ku dverám a už sa neobzrel.")
    assert book_matter([TITLE_PAGE, PROSE_PAGE, PROSE_PAGE, last])[-1] is False


def test_an_epilogue_whose_paragraphs_start_with_imprint_words_is_read():
    epilogue = "\n\n".join([
        "Vydala sa na cestu ešte za tmy, keď v dedine všetci spali.",
        "Zdroj jej sily bol v tom, čo jej povedala matka pred smrťou.",
        "Preklad listu, ktorý jej nechal otec, nosila stále pri sebe.",
        "Keď prišla k rieke, sadla si na kameň a dlho sa dívala na vodu.",
        "Potom vstala a pokračovala ďalej, lebo vedela, že sa už nevráti.",
        "A tak sa skončil jej príbeh, aspoň ten, ktorý poznáme my.",
    ])
    assert book_matter([PROSE_PAGE, PROSE_PAGE, epilogue]) == [False, False, False]


def test_a_poem_titled_obsah_in_the_middle_of_a_book_is_read():
    poem = "Obsah\n\nčo zostalo v nás\npo všetkých tých rokoch\nprázdny stôl\nstará lampa\ndva hrnčeky"
    assert book_matter([PROSE_PAGE, poem, PROSE_PAGE]) == [False, False, False]


def test_an_imprint_after_a_dedication_is_skipped():
    assert book_matter([TITLE_PAGE, "Mojej matke.", IMPRINT_PAGE, PROSE_PAGE]) == [
        True, True, True, False]


def test_a_long_title_page_before_the_imprint_is_skipped():
    title = "Pavol Dobšinský\nProstonárodné\nslovenské povesti\nZväzok prvý\nPovesť.\nLevoča\n1858"
    assert book_matter([title, IMPRINT_PAGE, PROSE_PAGE]) == [True, True, False]


@pytest.mark.parametrize("imprint", [
    "Published in 2019 by Penguin Books\nPrinted and bound in Great Britain\n"
    "All rights reserved\nA CIP catalogue record for this book is available",
    "Vydavateľ: Artforum\nZodpovedná redaktorka: Jana Nová\nNávrh obálky: Peter Starý\n"
    "Tlačiareň Svornosť",
    BACK_IMPRINT,
])
def test_imprints_in_their_usual_wordings_are_skipped(imprint):
    assert book_matter([PROSE_PAGE, imprint]) == [False, True]


def test_the_second_page_of_a_long_contents_is_skipped():
    first = "Obsah\nKapitola 1 Príchod 5\nKapitola 2 Mlyn 21\nKapitola 3 Noc 40\nKapitola 8 Hora 101"
    second = ("Kapitola 9 Návrat 120\nKapitola 10 Búrka 134\nKapitola 11 Ráno 150\n"
              "Kapitola 12 Koniec 161\nDoslov 170")
    assert book_matter([PROSE_PAGE, PROSE_PAGE, first, second]) == [False, False, True, True]


def test_an_annotated_old_style_contents_is_skipped():
    page = ("Obsah\n\nI. Kde sa hovorí o tom, ako Janko prišiel do mesta. 5\n"
            "II. Ako sa Janko stretol so starým mlynárom. 17\n"
            "III. Čo sa stalo v noci na mlyne. 29\n"
            "IV. Ako Janko odišiel a už sa nevrátil. 44")
    assert is_contents_page(page)


def test_a_scanned_contents_with_one_misread_page_number_is_skipped():
    page = "Obsah\nPrvá kapitola 5\nDruhá kapitola 23\nTretia kapitola 2\nŠtvrtá kapitola 47\nDoslov 60"
    assert is_contents_page(page)



# --- third review ------------------------------------------------------------

def test_a_poetry_pdf_with_no_title_page_keeps_its_first_poem():
    pages = [UNPUNCTUATED_POEM] * 3
    assert book_matter(pages) == [False, False, False]


def test_a_one_page_poem_is_never_blanked():
    assert book_matter([UNPUNCTUATED_POEM]) == [False]


def test_a_book_that_opens_straight_into_the_story_keeps_its_first_page():
    opener = "Dom v stráni\n\nI.\n\nBolo to dávno, keď ešte\nstál mlyn pri rieke"
    assert book_matter([opener, PROSE_PAGE, PROSE_PAGE]) == [False, False, False]


def test_a_motto_poem_between_the_imprint_and_the_contents_is_read():
    contents = "Obsah\n\nPrvá kapitola 5\nDruhá kapitola 20\nTretia kapitola 41"
    pages = [TITLE_PAGE, IMPRINT_PAGE, UNPUNCTUATED_POEM, contents, PROSE_PAGE]
    assert book_matter(pages) == [True, True, False, True, False]


def test_a_poem_titled_obsah_in_a_book_of_poems_is_read():
    poem_obsah = "Obsah\n\nčo zostalo v nás\npo všetkých tých rokoch\nprázdny stôl\nstará lampa"
    pages = [UNPUNCTUATED_POEM] * 3 + [poem_obsah] + [UNPUNCTUATED_POEM] * 2
    assert not any(book_matter(pages))


def test_a_chronology_after_the_contents_is_read():
    contents = "Obsah\n\nÚvod 5\nPrvá kapitola 12\nDruhá kapitola 29"
    chronology = ("Chronológia\n\nNarodil sa v Uhrovci 1815\nŠtudoval v Bratislave 1829\n"
                  "Odišiel do Halle 1838\nVydal Slovanstvo 1851\nZomrel v Modre 1856")
    assert book_matter([TITLE_PAGE, contents, chronology, PROSE_PAGE, PROSE_PAGE])[2] is False


def test_a_page_starting_with_the_last_word_obsah_of_a_sentence_is_read():
    orphan = ("obsah.\n— Koľko ich bolo? — Dvanásť, pane. Bolo ich 12\n"
              "— A koľko prišlo späť? — Len 5\n— A zajtra? — Ďalších 20")
    assert book_matter([TITLE_PAGE, PROSE_PAGE, orphan, PROSE_PAGE, PROSE_PAGE])[2] is False


@pytest.mark.parametrize("last_page", [
    "Redaktor: Ďakujem za rozhovor a želám veľa úspechov\nNovák: Ďakujem, aj vám.\n"
    "Redaktor: Dovidenia.",
    "REDAKTOR: No tak, ideme\nKOREKTORKA: Ideme\n(Odchádzajú. Opona.)",
])
def test_an_interview_or_play_ending_with_speaker_labels_is_read(last_page):
    assert book_matter([PROSE_PAGE, PROSE_PAGE, last_page])[-1] is False


# --- fourth review -----------------------------------------------------------

ANTHOLOGY_POEM = (UNPUNCTUATED_POEM +
                  "\n\nZdroj: Rúfus, M.: Studňa. Bratislava, 1998\n© Milan Rúfus – dedičia")


def test_an_anthology_poem_with_its_source_and_copyright_is_read():
    assert book_matter([TITLE_PAGE, IMPRINT_PAGE, ANTHOLOGY_POEM, PROSE_PAGE, PROSE_PAGE])[2] is False
    assert book_matter([TITLE_PAGE, IMPRINT_PAGE, PROSE_PAGE, PROSE_PAGE, ANTHOLOGY_POEM])[4] is False


def test_a_poem_titled_obsah_in_a_poetry_book_with_an_imprint_is_read():
    poem_obsah = "Obsah\n\nčo zostalo v nás\npo všetkých tých rokoch\nprázdny stôl\nstará lampa"
    pages = [TITLE_PAGE, IMPRINT_PAGE, UNPUNCTUATED_POEM, poem_obsah,
             UNPUNCTUATED_POEM, UNPUNCTUATED_POEM]
    assert book_matter(pages)[3] is False


@pytest.mark.parametrize("first_line", ["obsah?", "obsah,", "obsah…"])
def test_a_page_starting_with_a_stray_obsah_is_read(first_line):
    page = (f"{first_line}\n— Koľko ich bolo? — Dvanásť, pane. Bolo ich 12\n"
            "— A koľko prišlo späť? — Len 5\n— A zajtra? — Ďalších 20")
    assert book_matter([TITLE_PAGE, PROSE_PAGE, page, PROSE_PAGE, PROSE_PAGE])[2] is False


def test_a_contents_heading_with_a_colon_is_recognised():
    assert is_contents_page("Obsah:\n\nÚvod 5\nKapitola 11\nKoniec 29")


def test_a_contents_page_with_long_dot_leaders_is_recognised():
    page = ("Obsah\nÚvod . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . 4\n"
            "Zakliata hora . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . 10\n"
            "Laktibrada . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . 20")
    assert is_contents_page(page)


def test_a_contents_page_whose_entries_the_pdf_reader_ran_together_is_recognised():
    page = ("Obsah\nÚvod . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . 4\n"
            "Zakliata hora . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . "
            "Laktibrada . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . 10\n20")
    assert is_contents_page(page)
