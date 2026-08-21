import pytest

from audiobookify.language import (ENGLISH, SLOVAK, detect_language,
                                   normalise_code, resolve_language)

SLOVAK_PROSE = (
    "Bola raz jedna malá dievčinka, ktorá sa volala Alica. Sedela na brehu rieky "
    "vedľa svojej sestry a veľmi sa nudila. Zrazu okolo nej prebehol biely králik "
    "s ružovými očami, ktorý si pozeral na vreckové hodinky."
)

# The hard case: real Slovak with not one Slovak-specific letter in it, so the
# character test cannot help and only the stopwords can decide.
SLOVAK_WITHOUT_DIACRITICS = (
    "Bol raz jeden mladý muž a ten sa vybral do sveta. Na ceste stretol starca, "
    "ktory mu dal radu, aby sa nikdy nevracal do mesta, kde sa narodil. "
    "Mladý muž ho poslúchol a odišiel za more, kde si postavil dom."
)

ENGLISH_PROSE = (
    "Alice was beginning to get very tired of sitting by her sister on the bank, "
    "and of having nothing to do. Once or twice she had peeped into the book her "
    "sister was reading, but it had no pictures or conversations in it."
)


@pytest.mark.parametrize("declared,expected", [
    ("sk", SLOVAK), ("sk-SK", SLOVAK), ("sk_SK", SLOVAK), ("SLK", SLOVAK),
    ("en", ENGLISH), ("en-GB", ENGLISH), ("eng", ENGLISH), ("EN_US", ENGLISH),
])
def test_language_codes_are_normalised(declared, expected):
    assert normalise_code(declared) == expected


@pytest.mark.parametrize("declared", ["", None, "de", "fr-FR", "zz", "  "])
def test_unrecognised_codes_return_none(declared):
    assert normalise_code(declared) is None


def test_slovak_prose_is_detected():
    assert detect_language(SLOVAK_PROSE) == SLOVAK


def test_slovak_without_special_letters_is_still_detected():
    """The character shortcut cannot fire here; the stopwords must carry it."""
    assert detect_language(SLOVAK_WITHOUT_DIACRITICS) == SLOVAK


def test_english_prose_is_detected():
    assert detect_language(ENGLISH_PROSE) == ENGLISH


def test_english_is_not_flipped_by_a_stray_accent():
    assert detect_language("The café was quiet. " + ENGLISH_PROSE) == ENGLISH


def test_too_little_text_falls_back_to_the_default():
    assert detect_language("Hello.") == ENGLISH
    assert detect_language("") == ENGLISH


def test_declared_metadata_wins_over_the_text():
    """A publisher saying 'this is Slovak' beats our guess about English words."""
    assert resolve_language("sk", ENGLISH_PROSE) == SLOVAK


def test_text_is_consulted_when_metadata_is_missing():
    assert resolve_language(None, SLOVAK_PROSE) == SLOVAK


def test_text_is_consulted_when_metadata_is_a_language_we_cannot_voice():
    assert resolve_language("de-DE", SLOVAK_PROSE) == SLOVAK


def test_explicit_override_beats_everything():
    assert resolve_language("sk", SLOVAK_PROSE, override="en") == ENGLISH


@pytest.mark.parametrize("word", ["café", "résumé", "naïve", "olé", "fiancée"])
def test_accented_english_loanwords_do_not_look_slovak(word):
    """Acute accents alone are not evidence: English uses them in loanwords."""
    assert detect_language(f"They met at the {word} yesterday. " + ENGLISH_PROSE) == ENGLISH


@pytest.mark.parametrize("character", sorted("äčďĺľňôŕšťž"))
def test_slovak_specific_letters_are_conclusive(character):
    assert detect_language(f"Toto je {character}ilý text a nič viac o tom.") == SLOVAK


# --- robustness rules added after measuring on adversarial text ---------------
# A wrong language reads the entire audiobook in the wrong accent, so both of
# these failure modes were worth pinning.

def test_a_single_quoted_slovak_word_does_not_flip_english():
    """One Slovak word inside English prose was flipping the whole book."""
    text = ('She said "ďakujem" and smiled, then continued reading the book '
            'she had borrowed from the library last week.')
    assert detect_language(text) == ENGLISH


def test_slovak_without_any_diacritics_is_still_detected():
    """Short Slovak typed without accents was falling through to English."""
    text = ("Bol raz jeden mlady muz a ten sa vybral do sveta. Na ceste stretol "
            "starca, ktory mu dal radu, aby sa nikdy nevracal do mesta.")
    assert detect_language(text) == SLOVAK


def test_real_slovak_prose_is_detected_by_its_letters():
    text = "Ľudia v dedine hovorili o tom celé týždne. Bôľ v jej srdci bol veľký."
    assert detect_language(text) == SLOVAK


def test_slovak_containing_english_names_stays_slovak():
    text = ("Peter a John sa stretli v Bratislave. Hovorili o tom, čo sa stalo "
            "minulý týždeň v Londýne.")
    assert detect_language(text) == SLOVAK


def test_repeated_english_loanwords_do_not_accumulate_into_slovak():
    assert detect_language("The naïve café owner reviewed the résumé. " * 6) == ENGLISH


def test_slovak_technical_prose_is_detected():
    text = ("Zariadenie sa pripája k sieti pomocou kábla. Po pripojení sa "
            "automaticky spustí aktualizácia systému.")
    assert detect_language(text) == SLOVAK
