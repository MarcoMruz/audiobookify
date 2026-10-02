import json

from audiobookify.library import (LibraryEntry, list_library, read_entry,
                                  write_manifest)

MANIFEST = "audiobook.json"


def make_book(root, name, *, files=("01 One.mp3", "02 Two.mp3"), manifest=True,
              title=None, seconds=120.0):
    folder = root / name
    folder.mkdir(parents=True, exist_ok=True)
    for index, filename in enumerate(files):
        (folder / filename).write_bytes(b"audio" * 100)
    if manifest:
        write_manifest(folder, title=title or name, author="A. Writer",
                       language="sk", kind="chapters",
                       chapters=[{"title": f"Ch {i}", "seconds": seconds / len(files)}
                                 for i in range(len(files))],
                       total_seconds=seconds)
    return folder


# --- scanning ----------------------------------------------------------------

def test_a_missing_library_directory_is_empty_not_an_error(tmp_path):
    assert list_library(tmp_path / "nothing-here") == []


def test_an_empty_library_directory_is_empty(tmp_path):
    assert list_library(tmp_path) == []


def test_a_finished_audiobook_is_listed(tmp_path):
    make_book(tmp_path, "Poznamky")
    entries = list_library(tmp_path)
    assert len(entries) == 1
    assert entries[0].title == "Poznamky"
    assert entries[0].chapter_count == 2


def test_several_audiobooks_are_all_listed(tmp_path):
    for name in ("Alfa", "Beta", "Gama"):
        make_book(tmp_path, name)
    assert {e.title for e in list_library(tmp_path)} == {"Alfa", "Beta", "Gama"}


def test_newest_first(tmp_path):
    """Sorted on when the book was made, which is what the manifest records --
    not on file timestamps, which a backup or a copy would rewrite."""
    for name, created in (("Oldest", "2026-01-01T09:00:00+00:00"),
                          ("Middle", "2026-06-01T09:00:00+00:00"),
                          ("Newest", "2026-08-01T09:00:00+00:00")):
        folder = make_book(tmp_path, name)
        data = json.loads((folder / MANIFEST).read_text(encoding="utf-8"))
        data["created"] = created
        (folder / MANIFEST).write_text(json.dumps(data), encoding="utf-8")

    assert [e.title for e in list_library(tmp_path)] == ["Newest", "Middle", "Oldest"]


def test_books_finished_in_the_same_second_still_have_a_stable_order(tmp_path):
    import os

    for index, name in enumerate(("First", "Second")):
        folder = make_book(tmp_path, name)
        data = json.loads((folder / MANIFEST).read_text(encoding="utf-8"))
        data["created"] = "2026-08-01T09:00:00+00:00"
        (folder / MANIFEST).write_text(json.dumps(data), encoding="utf-8")
        os.utime(folder, (1_000_000 + index * 10, 1_000_000 + index * 10))

    assert [e.title for e in list_library(tmp_path)] == ["Second", "First"]


def test_a_folder_with_no_audio_is_not_an_audiobook(tmp_path):
    (tmp_path / "just-notes").mkdir()
    (tmp_path / "just-notes" / "readme.txt").write_text("hello")
    assert list_library(tmp_path) == []


def test_loose_files_beside_the_folders_are_ignored(tmp_path):
    make_book(tmp_path, "Real")
    (tmp_path / "stray.mp3").write_bytes(b"audio")
    assert [e.title for e in list_library(tmp_path)] == ["Real"]


# --- the manifest, and surviving without one ---------------------------------

def test_the_manifest_carries_what_the_list_needs(tmp_path):
    folder = make_book(tmp_path, "Kniha", title="Skutočný názov", seconds=3600.0)
    data = json.loads((folder / MANIFEST).read_text(encoding="utf-8"))
    assert data["title"] == "Skutočný názov"
    assert data["author"] == "A. Writer"
    assert data["total_seconds"] == 3600.0
    assert data["created"]


def test_the_manifest_keeps_the_genre(tmp_path):
    folder = make_book(tmp_path, "Kniha")
    write_manifest(folder, title="Kniha", author="A. Writer", language="sk", kind="chapters",
                   chapters=[], total_seconds=0, genre="Fantasy")
    assert json.loads((folder / MANIFEST).read_text(encoding="utf-8"))["genre"] == "Fantasy"


def test_a_book_without_a_genre_writes_none(tmp_path):
    folder = make_book(tmp_path, "Kniha")
    assert "genre" not in json.loads((folder / MANIFEST).read_text(encoding="utf-8"))


def test_the_real_title_is_shown_not_the_folder_name(tmp_path):
    make_book(tmp_path, "Kniha", title="Skutočný názov")
    assert list_library(tmp_path)[0].title == "Skutočný názov"


def test_an_audiobook_without_a_manifest_is_still_listed(tmp_path):
    """Anything produced before manifests existed, or copied in by hand, must
    still appear rather than silently vanishing from the library."""
    make_book(tmp_path, "Older Book", manifest=False)
    entry = list_library(tmp_path)[0]
    assert entry.title == "Older Book"
    assert entry.chapter_count == 2


def test_a_corrupt_manifest_falls_back_to_the_files_on_disk(tmp_path):
    folder = make_book(tmp_path, "Damaged")
    (folder / MANIFEST).write_text("{not json at all")
    entry = list_library(tmp_path)[0]
    assert entry.title == "Damaged"
    assert entry.chapter_count == 2


def test_a_single_file_audiobook_is_one_chapter_entry(tmp_path):
    make_book(tmp_path, "Whole Book", files=("Whole Book.m4b",))
    entry = list_library(tmp_path)[0]
    assert entry.kind == "chapters" or entry.kind == "single"
    assert entry.chapter_count == 1


def test_entries_point_at_something_that_exists(tmp_path):
    make_book(tmp_path, "Kniha")
    entry = list_library(tmp_path)[0]
    assert entry.folder.is_dir()
    assert entry.audio_files
    for path in entry.audio_files:
        assert (entry.folder / path).is_file()


def test_read_entry_returns_none_for_a_folder_that_is_not_a_book(tmp_path):
    empty = tmp_path / "empty"
    empty.mkdir()
    assert read_entry(empty) is None


def test_entry_is_serialisable_for_the_protocol(tmp_path):
    make_book(tmp_path, "Kniha")
    payload = list_library(tmp_path)[0].as_dict()
    json.dumps(payload)          # must not raise
    assert payload["title"] == "Kniha"
    assert isinstance(payload["folder"], str)
    assert isinstance(payload["chapter_count"], int)


def test_hidden_folders_are_skipped(tmp_path):
    make_book(tmp_path, ".hidden-working")
    make_book(tmp_path, "Real")
    assert [e.title for e in list_library(tmp_path)] == ["Real"]


def test_a_conversion_still_in_progress_is_not_listed(tmp_path):
    """The converter writes into a dotted working folder; a half-finished book
    must not appear in the library."""
    make_book(tmp_path, ".Kniha-working")
    assert list_library(tmp_path) == []


# --- chapters, so the app can list them ---------------------------------------

def _write(folder, chapters, files):
    folder.mkdir(parents=True, exist_ok=True)
    for name in files:
        (folder / name).write_bytes(b"audio")
    write_manifest(folder, title="Kniha", author="A. Writer", language="sk",
                   kind="chapters", chapters=chapters, total_seconds=720.0)


def test_a_chapter_carries_the_title_the_reader_will_see(tmp_path):
    """The file is `01 Prvá kapitola.mp3`; the reader should hear about
    "Prvá kapitola". The manifest already knows both."""
    folder = tmp_path / "Kniha"
    _write(folder,
           [{"title": "Prvá kapitola", "seconds": 240.0},
            {"title": "Druhá kapitola", "seconds": 480.0}],
           ["01 Prvá kapitola.mp3", "02 Druhá kapitola.mp3"])

    entry = read_entry(folder).as_dict()
    assert [c["title"] for c in entry["chapters"]] == ["Prvá kapitola", "Druhá kapitola"]
    assert [c["seconds"] for c in entry["chapters"]] == [240.0, 480.0]
    assert [c["file"] for c in entry["chapters"]] == ["01 Prvá kapitola.mp3",
                                                      "02 Druhá kapitola.mp3"]


def test_a_book_of_more_than_ninety_nine_chapters_pairs_each_title_with_its_own_file(tmp_path):
    """Files are numbered `99`, `100`: by name alone `100` sorts before `11`, and
    every title after chapter 10 was heard over another chapter's audio."""
    folder = tmp_path / "Kniha"
    names = [f"{index:02d} Ch {index}.m4a" for index in range(1, 121)]
    _write(folder, [{"title": f"Ch {index}", "seconds": float(index)} for index in range(1, 121)],
           list(reversed(names)))

    chapters = read_entry(folder).as_dict()["chapters"]
    assert [c["file"] for c in chapters] == names
    assert all(c["title"] == c["file"][:-4].split(" ", 1)[1] for c in chapters)


def test_a_book_with_no_manifest_still_lists_its_chapters(tmp_path):
    """A damaged manifest must never cost the reader the chapter list; the
    filenames are a worse title than the manifest's, and far better than none."""
    folder = tmp_path / "Kniha"
    folder.mkdir()
    for name in ("01 One.mp3", "02 Two.mp3"):
        (folder / name).write_bytes(b"audio")

    entry = read_entry(folder).as_dict()
    assert [c["title"] for c in entry["chapters"]] == ["01 One", "02 Two"]
    assert [c["file"] for c in entry["chapters"]] == ["01 One.mp3", "02 Two.mp3"]
    assert all(c["seconds"] == 0.0 for c in entry["chapters"])


def test_a_manifest_that_disagrees_with_the_files_falls_back_to_the_files(tmp_path):
    """Trusting a stale manifest would offer a chapter that cannot be shared."""
    folder = tmp_path / "Kniha"
    _write(folder,
           [{"title": "Only One", "seconds": 240.0}],
           ["01 One.mp3", "02 Two.mp3"])

    entry = read_entry(folder).as_dict()
    assert [c["title"] for c in entry["chapters"]] == ["01 One", "02 Two"]


def test_a_single_file_audiobook_has_one_chapter_entry(tmp_path):
    folder = tmp_path / "Kniha"
    folder.mkdir()
    (folder / "Kniha.m4b").write_bytes(b"audio")

    entry = read_entry(folder).as_dict()
    assert [c["file"] for c in entry["chapters"]] == ["Kniha.m4b"]


# --- the book's own identity ----------------------------------------------------

def test_every_new_audiobook_is_given_its_own_id(tmp_path):
    first, second = make_book(tmp_path, "Audiobook"), make_book(tmp_path, "Audiobook (2)")
    ids = [read_entry(first).id, read_entry(second).id]
    assert all(ids) and ids[0] != ids[1]


def test_the_id_stays_the_same_every_time_the_library_is_read(tmp_path):
    folder = make_book(tmp_path, "Povesti")
    assert read_entry(folder).id == read_entry(folder).id


def test_the_id_travels_with_a_copied_folder(tmp_path):
    import shutil
    folder = make_book(tmp_path / "one", "Povesti")
    copy = tmp_path / "two" / "Povesti"
    shutil.copytree(folder, copy)
    assert read_entry(copy).id == read_entry(folder).id


def test_a_book_made_before_ids_existed_has_none_and_is_still_listed(tmp_path):
    folder = tmp_path / "Old"
    folder.mkdir()
    (folder / "01 One.mp3").write_bytes(b"x")
    assert read_entry(folder).id == ""


def test_the_id_is_sent_to_the_app(tmp_path):
    folder = make_book(tmp_path, "Povesti")
    assert read_entry(folder).as_dict()["id"] == read_entry(folder).id


def test_a_manifest_takes_the_id_it_is_given(tmp_path):
    path = write_manifest(tmp_path, title="T", author="A", language="sk", kind="chapters",
                          chapters=[], total_seconds=0, book_id="abc123")
    assert json.loads(path.read_text(encoding="utf-8"))["id"] == "abc123"


def test_a_manifest_without_an_id_gets_a_new_one(tmp_path):
    path = write_manifest(tmp_path, title="T", author="A", language="sk", kind="chapters",
                          chapters=[], total_seconds=0)
    assert len(json.loads(path.read_text(encoding="utf-8"))["id"]) == 32
