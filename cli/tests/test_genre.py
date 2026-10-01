from audiobookify.genre import genre_from_subjects


def test_the_first_subject_is_the_genre():
    assert genre_from_subjects(["Fantasy", "Dragons"]) == "Fantasy"


def test_a_category_path_is_shelved_under_its_first_part():
    assert genre_from_subjects(["Fiction / Fantasy / Epic"]) == "Fiction"
    assert genre_from_subjects(["History -- Europe"]) == "History"


def test_a_shouted_subject_is_written_as_a_word():
    assert genre_from_subjects(["FICTION"]) == "Fiction"


def test_a_short_capitalised_subject_stays_as_it_is():
    assert genre_from_subjects(["SCI"]) == "SCI"


def test_catalogue_codes_are_skipped_for_the_next_subject():
    assert genre_from_subjects(["FIC009000", "823.914", "Detektívka"]) == "Detektívka"


def test_no_subjects_is_no_genre():
    assert genre_from_subjects([]) is None
    assert genre_from_subjects(["", "  "]) is None
    assert genre_from_subjects(["FIC009000"]) is None
