import pytest

from audiobookify.book import Book, Chapter, select_chapters
from audiobookify.errors import NoChaptersChosenError


def book_of(*titles):
    return Book(title="B", author="A",
                chapters=[Chapter(title=t, text=f"text of {t} " * 20) for t in titles])


def test_no_selection_means_the_whole_book():
    book = book_of("One", "Two", "Three")
    assert [c.title for c in select_chapters(book.chapters, None)] == ["One", "Two", "Three"]


def test_only_the_chosen_chapters_are_returned():
    book = book_of("One", "Two", "Three", "Four")
    assert [c.title for c in select_chapters(book.chapters, [0, 2])] == ["One", "Three"]


def test_book_order_is_kept_however_the_selection_arrives():
    """She might tick the last chapter first; the audiobook must still read in
    the order the author wrote."""
    book = book_of("One", "Two", "Three")
    assert [c.title for c in select_chapters(book.chapters, [2, 0, 1])] == ["One", "Two", "Three"]


def test_duplicates_do_not_duplicate_audio():
    book = book_of("One", "Two")
    assert [c.title for c in select_chapters(book.chapters, [1, 1, 1])] == ["Two"]


def test_indices_that_do_not_exist_are_ignored():
    book = book_of("One", "Two")
    assert [c.title for c in select_chapters(book.chapters, [0, 99, -5])] == ["One"]


def test_choosing_nothing_is_a_plain_language_error():
    book = book_of("One", "Two")
    with pytest.raises(NoChaptersChosenError) as caught:
        select_chapters(book.chapters, [])
    assert caught.value.message and caught.value.suggestion
    assert "chapter" in caught.value.message.lower()


def test_a_selection_of_only_invalid_indices_is_the_same_as_choosing_nothing():
    book = book_of("One", "Two")
    with pytest.raises(NoChaptersChosenError):
        select_chapters(book.chapters, [42])


def test_selecting_every_chapter_is_the_whole_book():
    book = book_of("One", "Two", "Three")
    assert select_chapters(book.chapters, [0, 1, 2]) == book.chapters


def test_the_returned_chapters_are_the_originals_not_copies():
    book = book_of("One", "Two")
    assert select_chapters(book.chapters, [0])[0] is book.chapters[0]
