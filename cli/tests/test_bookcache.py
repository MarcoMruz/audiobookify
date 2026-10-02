import io
import os

from audiobookify import bookcache
from audiobookify.sidecar import Sidecar

PARSER_HOME = bookcache


def counting_parser(monkeypatch):
    calls = []
    real = PARSER_HOME.extract_markdown

    def spy(path):
        calls.append(path)
        return real(path)
    monkeypatch.setattr(PARSER_HOME, "extract_markdown", spy)
    return calls


def book_file(tmp_path):
    book = tmp_path / "kniha.md"
    book.write_text("# Kapitola\n\nDobrý deň. Toto je veta.\n" * 5)
    return book


def estimate(sidecar, book):
    sidecar._run_estimate({"input": str(book), "language": "sk"}, sidecar._latest.begin())


def test_two_estimates_on_the_same_book_read_it_once(monkeypatch, tmp_path):
    calls = counting_parser(monkeypatch)
    sidecar = Sidecar(out=io.StringIO(), voice_dir=tmp_path / "voices", workers=1)
    book = book_file(tmp_path)
    estimate(sidecar, book)
    estimate(sidecar, book)
    assert len(calls) == 1


def test_inspecting_then_estimating_reads_the_book_once(monkeypatch, tmp_path):
    calls = counting_parser(monkeypatch)
    sidecar = Sidecar(out=io.StringIO(), voice_dir=tmp_path / "voices", workers=1)
    book = book_file(tmp_path)
    sidecar._inspect({"input": str(book)})
    estimate(sidecar, book)
    assert len(calls) == 1


def test_a_book_changed_on_disk_is_read_again(monkeypatch, tmp_path):
    calls = counting_parser(monkeypatch)
    sidecar = Sidecar(out=io.StringIO(), voice_dir=tmp_path / "voices", workers=1)
    book = book_file(tmp_path)
    estimate(sidecar, book)
    book.write_text("# Iná\n\nÚplne iný text knihy.\n" * 5)
    stat = book.stat()
    os.utime(book, ns=(stat.st_atime_ns, stat.st_mtime_ns + 10_000_000))
    estimate(sidecar, book)
    assert len(calls) == 2


def test_changing_a_read_book_does_not_change_the_kept_copy(tmp_path):
    sidecar = Sidecar(out=io.StringIO(), voice_dir=tmp_path / "voices", workers=1)
    book = book_file(tmp_path)
    first = sidecar._parse(str(book))
    first.language = "en"
    first.chapters = []
    second = sidecar._parse(str(book))
    assert second.language == "sk" and second.chapters
