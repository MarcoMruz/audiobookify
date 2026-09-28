"""The titles a reader invents when a book gives it none."""

from audiobookify.book import Chapter, localise_titles


def titles(chapters):
    return [chapter.title for chapter in chapters]


def test_invented_titles_are_said_in_slovak_for_a_slovak_book():
    chapters = [Chapter("Beginning", "a"), Chapter("Part 1", "b"),
                Chapter("Chapter 12", "c")]
    assert titles(localise_titles(chapters, "sk")) == ["Začiatok", "Časť 1", "Kapitola 12"]


def test_an_english_book_keeps_its_titles():
    chapters = [Chapter("Beginning", "a"), Chapter("Part 1", "b")]
    assert titles(localise_titles(chapters, "en")) == ["Beginning", "Part 1"]


def test_an_authors_own_title_is_never_translated():
    chapters = [Chapter("Part 1: The Road North", "a"), Chapter("Prvá cesta", "b")]
    assert titles(localise_titles(chapters, "sk")) == ["Part 1: The Road North", "Prvá cesta"]


def test_the_text_is_untouched():
    chapters = [Chapter("Part 1", "Alica začínala.")]
    assert localise_titles(chapters, "sk")[0].text == "Alica začínala."
