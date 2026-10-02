"""What the app is told about a book before it is converted."""

from __future__ import annotations

from .book import Book

#: Rough spoken length, for showing "about 12 minutes" beside a chapter before
#: anything has been synthesised. Five characters per word is the usual English
#: and Slovak average; 173 wpm is this app's own measured pace at normal speed.
CHARACTERS_PER_WORD = 5.0
WORDS_PER_MINUTE = 173.0


def estimated_seconds(characters: int) -> float:
    return characters / CHARACTERS_PER_WORD / WORDS_PER_MINUTE * 60.0


def describe_book(book: Book) -> dict:
    return {
        "title": book.title,
        "author": book.author,
        "chapters": len(book.chapters),
        "chapter_list": [
            {"index": index, "title": chapter.title,
             "characters": len(chapter.text),
             "estimated_seconds": round(estimated_seconds(len(chapter.text)), 1)}
            for index, chapter in enumerate(book.chapters)
        ],
        "characters": book.total_characters,
        "language": book.language,
        "scanned": book.was_scanned,
        "has_cover": book.cover is not None,
    }
