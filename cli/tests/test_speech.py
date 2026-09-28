"""Text as it should be *said*, not as it was written.

Every case here was found by phonemising the real text through the real voice
and reading what came back. Nothing is speculative.
"""

from audiobookify.speech import speak

# --- English -----------------------------------------------------------------

def test_a_roman_chapter_number_is_not_read_as_the_word_roman():
    """espeak says "chapter ROMAN fourteen" out loud. It really does."""
    assert speak("Chapter XIV.", "en") == "Chapter 14."


def test_the_pronoun_i_is_never_mistaken_for_a_roman_numeral():
    assert speak("I said I would.", "en") == "I said I would."


def test_a_bare_word_of_roman_letters_is_left_alone():
    assert speak("The mix was civil.", "en") == "The mix was civil."


def test_number_sign_is_read_as_the_word_number():
    assert speak("No. 5 was empty.", "en") == "Number 5 was empty."


def test_a_sentence_starting_with_no_is_not_turned_into_number():
    assert speak("No. It was empty.", "en") == "No. It was empty."


def test_a_title_keeps_its_word_but_loses_the_stop_that_breaks_the_name():
    """"Dr." expands correctly but the full stop lands a sentence-ending fall
    in the middle of somebody's name."""
    assert speak("Dr. Watson met Mrs. Hudson.", "en") == (
        "Doctor Watson met Missus Hudson.")


def test_a_range_of_numbers_is_read_as_a_range():
    assert speak("It took 3-4 days.", "en") == "It took 3 to 4 days."
    assert speak("From 1939–1945.", "en") == "From 1939 to 1945."


def test_a_hyphenated_word_is_not_a_range():
    assert speak("A well-known man.", "en") == "A well-known man."


def test_money_is_read_in_the_order_a_person_says_it():
    assert speak("It cost $15.50 today.", "en") == "It cost 15 dollars 50 today."
    assert speak("It cost $15 today.", "en") == "It cost 15 dollars today."


# --- Slovak ------------------------------------------------------------------

def test_slovak_abbreviations_become_the_words_they_stand_for():
    assert speak("Bolo to napr. takto.", "sk") == "Bolo to napríklad takto."
    assert speak("Jablká, hrušky atď.", "sk") == "Jablká, hrušky a tak ďalej."
    assert speak("Bol to tzv. pokus.", "sk") == "Bol to takzvaný pokus."


def test_a_number_sign_in_slovak_is_read_as_the_word():
    assert speak("Pozri č. 5.", "sk") == "Pozri číslo 5."
    assert speak("Na str. 12 to je.", "sk") == "Na strana 12 to je."


def test_a_decimal_comma_is_not_read_as_the_word_comma():
    """espeak says "pätnásť čiarka päťdesiat" -- it reads the punctuation."""
    assert speak("Stálo to 15,50 eura.", "sk") == "Stálo to 15 celá 50 eura."


def test_a_comma_between_words_is_still_a_comma():
    assert speak("Jablká, hrušky a slivky.", "sk") == "Jablká, hrušky a slivky."


def test_a_date_is_read_as_an_ordinal_the_way_it_is_spoken():
    """"10. mája" is "desiateho mája", never "desať mája"."""
    assert speak("Bolo to 10. mája 2026.", "sk") == (
        "Bolo to desiateho mája 2026.")
    assert speak("1. januára prišiel.", "sk") == "prvého januára prišiel."
    assert speak("21. decembra.", "sk") == "dvadsiateho prvého decembra."


def test_a_number_that_is_not_a_date_keeps_its_full_stop():
    assert speak("Mal 10. Potom odišiel.", "sk") == "Mal 10. Potom odišiel."


def test_a_slovak_range_is_read_with_the_slovak_word():
    assert speak("Trvalo to 3-4 dni.", "sk") == "Trvalo to 3 až 4 dni."


# --- both --------------------------------------------------------------------

def test_ordinary_prose_is_returned_exactly_as_it_was():
    for language in ("en", "sk"):
        text = "The rain fell heavily against the glass."
        assert speak(text, language) == text


def test_nothing_is_dropped_from_empty_text():
    assert speak("", "en") == ""
