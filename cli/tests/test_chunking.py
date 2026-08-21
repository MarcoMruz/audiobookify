import re

import pytest

from audiobookify.chunking import MAX_CHUNK_CHARACTERS, chunk_text, split_sentences

PROSE = (
    "It was a bright cold day in April, and the clocks were striking thirteen. "
    "Winston Smith, his chin nuzzled into his breast in an effort to escape the "
    "vile wind, slipped quickly through the glass doors of Victory Mansions.\n\n"
    "The hallway smelt of boiled cabbage and old rag mats. At one end of it a "
    "coloured poster, too large for indoor display, had been tacked to the wall."
)


def words(text: str) -> list[str]:
    return re.findall(r"\w+", text.lower())


def test_no_chunk_exceeds_the_limit():
    for chunk in chunk_text(PROSE, max_characters=120):
        assert len(chunk) <= 120


def test_no_chunk_is_empty():
    assert all(chunk.strip() for chunk in chunk_text(PROSE, max_characters=80))


def test_no_words_are_lost():
    assert words(" ".join(chunk_text(PROSE, max_characters=90))) == words(PROSE)


def test_short_sentences_are_packed_together():
    text = "One. Two. Three. Four. Five."
    assert chunk_text(text, max_characters=MAX_CHUNK_CHARACTERS) == [text]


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
    chunks = chunk_text(sentence, max_characters=80)
    assert all(len(chunk) <= 80 for chunk in chunks)
    assert words(" ".join(chunks)) == words(sentence)
    # Every chunk boundary lands on a whitespace/clause break in the original,
    # so no word is severed.
    for chunk in chunks:
        assert chunk.strip() == chunk
        assert "  " not in chunk


def test_unbreakable_run_is_hard_cut_but_not_dropped():
    blob = "a" * 250
    chunks = chunk_text(blob, max_characters=100)
    assert [len(c) for c in chunks] == [100, 100, 50]
    assert "".join(chunks) == blob


@pytest.mark.parametrize("limit", [50, 120, 400])
def test_limit_is_respected_for_several_budgets(limit):
    assert all(len(chunk) <= limit for chunk in chunk_text(PROSE, max_characters=limit))
