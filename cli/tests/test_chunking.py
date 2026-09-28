import re

import pytest

from audiobookify.chunking import (MAX_CHUNK_CHARACTERS, MAX_SENTENCE_CHARACTERS,
                                   chunk_text, split_sentences)


def texts(chunks):
    return [chunk.text for chunk in chunks]

PROSE = (
    "It was a bright cold day in April, and the clocks were striking thirteen. "
    "Winston Smith, his chin nuzzled into his breast in an effort to escape the "
    "vile wind, slipped quickly through the glass doors of Victory Mansions.\n\n"
    "The hallway smelt of boiled cabbage and old rag mats. At one end of it a "
    "coloured poster, too large for indoor display, had been tacked to the wall."
)


def words(text: str) -> list[str]:
    return re.findall(r"\w+", text.lower())


def test_packing_stops_at_the_limit_once_a_sentence_has_ended():
    """The limit governs how many sentences are batched, not where a sentence
    may be cut. A single sentence longer than the limit is left whole."""
    for chunk in chunk_text(PROSE, max_characters=120):
        sentences = split_sentences(chunk.text)
        assert len(chunk.text) <= 120 or len(sentences) == 1


def test_no_chunk_is_empty():
    assert all(chunk.text.strip() for chunk in chunk_text(PROSE, max_characters=80))


def test_no_words_are_lost():
    assert words(" ".join(texts(chunk_text(PROSE, max_characters=90)))) == words(PROSE)


def test_short_sentences_are_packed_together():
    text = "One. Two. Three. Four. Five."
    assert texts(chunk_text(text, max_characters=MAX_CHUNK_CHARACTERS)) == [text]


def test_abbreviations_do_not_end_a_sentence():
    assert split_sentences("Dr. Watson arrived. He was late.") == [
        "Dr. Watson arrived.",
        "He was late.",
    ]


def test_initials_do_not_end_a_sentence():
    assert split_sentences("It was J. R. R. Tolkien. He wrote books.") == [
        "It was J. R. R. Tolkien.",
        "He wrote books.",
    ]


def test_over_long_sentence_breaks_at_a_clause_not_mid_word():
    sentence = (
        "The committee, having reviewed every submission received before the "
        "deadline, and having consulted at length with the external advisers, "
        "resolved to postpone its decision until the following quarter."
    )
    chunks = texts(chunk_text(sentence, max_characters=80, max_sentence=80))
    assert all(len(chunk) <= 80 for chunk in chunks)
    assert words(" ".join(chunks)) == words(sentence)
    # Every chunk boundary lands on a whitespace/clause break in the original,
    # so no word is severed.
    for chunk in chunks:
        assert chunk.strip() == chunk
        assert "  " not in chunk


def test_unbreakable_run_is_hard_cut_but_not_dropped():
    blob = "a" * 250
    chunks = texts(chunk_text(blob, max_characters=100, max_sentence=100))
    assert [len(c) for c in chunks] == [100, 100, 50]
    assert "".join(chunks) == blob


@pytest.mark.parametrize("limit", [50, 120, 400])
def test_limit_is_respected_for_several_budgets(limit):
    assert all(len(chunk.text) <= limit
               for chunk in chunk_text(PROSE, max_characters=limit,
                                       max_sentence=limit))


# --- a sentence is never cut in half --------------------------------------

LONG = ("She had walked the whole length of the river that morning, past the "
        "boathouses and the willows and the mill and the long grey wall behind "
        "which somebody was always burning something, past the bench where the "
        "old men sat and said nothing to each other for hours at a time, past "
        "boathouses and the willows and the place where the path gives out "
        "into nettles, thinking all the while about the letter and what it "
        "would mean to answer it honestly, and by the time she reached the "
        "bridge she had decided nothing at all.")


def test_a_sentence_longer_than_the_packing_limit_stays_whole():
    """Piper's prosody restarts at every call, so a sentence split across two
    calls arrives as two flat halves with a seam in the middle. Measured on the
    sample books, this happened to 1.2% of Alice's sentences."""
    assert len(LONG) > MAX_CHUNK_CHARACTERS
    assert texts(chunk_text(LONG)) == [LONG]


def test_a_whole_sentence_is_kept_even_when_packing_with_others():
    text = "Short one. " + LONG + " Short two."
    for chunk in chunk_text(text):
        assert LONG in chunk.text or LONG not in chunk.text.replace(LONG, "")
    assert any(LONG in chunk.text for chunk in chunk_text(text))


def test_a_sentence_beyond_all_reason_is_still_broken_up():
    """A run-on with no sentence end at all cannot be allowed to become one
    unbounded synthesis call."""
    runaway = "word " * 500
    chunks = chunk_text(runaway)
    assert len(chunks) > 1
    assert all(len(chunk.text) <= MAX_SENTENCE_CHARACTERS for chunk in chunks)


# --- what the silence after a chunk should be ------------------------------

def test_a_chunk_that_ends_a_paragraph_says_so():
    chunks = chunk_text("First para ends. It runs on.\n\nSecond para.")
    assert [chunk.ends_paragraph for chunk in chunks] == [True, True]

    # Within a paragraph, only the piece that closes it is marked.
    inner = chunk_text("One here. Two here.\n\nThree here.", max_characters=10)
    assert [chunk.ends_paragraph for chunk in inner] == [False, True, True]


def test_a_chunk_ending_mid_sentence_is_marked_as_unfinished():
    """The one place a real pause would be wrong: the sentence is still going."""
    runaway = "word " * 500
    assert not chunk_text(runaway)[0].ends_sentence


def test_a_chunk_ending_on_a_full_stop_ends_a_sentence():
    assert chunk_text("One. Two.")[0].ends_sentence


def test_a_chunk_never_spans_a_paragraph_break():
    """Packing across a paragraph loses the break: the chunk carries one flag,
    so every boundary inside it becomes no pause at all -- worse than the
    uniform gap it replaced."""
    chunks = chunk_text("First one.\n\nSecond one.\n\nThird one.")
    assert texts(chunks) == ["First one.", "Second one.", "Third one."]
    assert all(chunk.ends_paragraph for chunk in chunks)


def test_sentences_within_one_paragraph_still_pack_together():
    chunks = chunk_text("One. Two. Three.\n\nFour.")
    assert texts(chunks) == ["One. Two. Three.", "Four."]


def test_a_paragraph_that_breaks_mid_sentence_is_joined_to_the_next():
    """Badly converted books put every printed line in its own paragraph."""
    text = ("Alica začínala byť veľmi unavená z toho, ako sedela vedľa svojej\n\n"
            "sestry na brehu rieky.\n\nDruhý odsek.")
    chunks = chunk_text(text, language="sk", max_characters=40)
    assert chunks[0].text == ("Alica začínala byť veľmi unavená z toho, ako sedela "
                              "vedľa svojej sestry na brehu rieky.")
    assert chunks[0].ends_paragraph


def test_a_heading_without_a_full_stop_still_ends_its_paragraph():
    chunks = chunk_text("Druhá cesta\n\nNa druhý deň sme pokračovali.", language="sk",
                        max_characters=20)
    assert [c.text for c in chunks] == ["Druhá cesta", "Na druhý deň sme pokračovali."]
    assert chunks[0].ends_paragraph


def test_a_paragraph_ending_in_a_closing_single_quote_is_a_real_paragraph():
    chunks = chunk_text("‘I don’t know.’\n\nshe said, later.", max_characters=10)
    assert chunks[0].text == "‘I don’t know.’" and chunks[0].ends_paragraph
