import pytest

from audiobookify import voiceprep
from audiobookify.errors import VoiceMissingError


def test_status_lists_natural_first_with_download_sizes(tmp_path):
    status = voiceprep.voices_status(tmp_path)
    assert [item["voice"] for item in status["sk"]] == ["natural", "quick"]
    assert [item["voice"] for item in status["en"]] == ["natural", "quick", "expressive"]
    sizes = {(code, item["voice"]): item["download_mb"]
             for code, items in status.items() for item in items}
    assert sizes[("sk", "natural")] == 3000 and sizes[("en", "expressive")] == 3000
    assert sizes[("en", "natural")] == 353
    assert sizes[("sk", "quick")] == 63
    assert not any(item["installed"] for items in status.values() for item in items)


def test_omnivoice_installed_once_counts_for_both_languages(tmp_path):
    (tmp_path / "omnivoice").mkdir()
    (tmp_path / "omnivoice" / ".complete").write_text("x")
    status = voiceprep.voices_status(tmp_path)
    assert next(i for i in status["sk"] if i["voice"] == "natural")["installed"]
    assert next(i for i in status["en"] if i["voice"] == "expressive")["installed"]
    assert not next(i for i in status["en"] if i["voice"] == "natural")["installed"]


@pytest.mark.parametrize("choice,language", [("natural", "sk"), ("natural", "en"), ("quick", "sk")])
def test_offline_a_missing_voice_is_the_plain_error(tmp_path, choice, language):
    with pytest.raises(VoiceMissingError):
        voiceprep.ensure_engine(choice, language, tmp_path, False)


def test_a_missing_voice_is_installed_by_its_own_engine(monkeypatch, tmp_path):
    made = []
    monkeypatch.setattr(voiceprep, "install_omni", lambda d, cb: made.append("omni"))
    monkeypatch.setattr(voiceprep, "install_kokoro", lambda d, cb: made.append("kokoro"))
    monkeypatch.setattr(voiceprep, "ensure_voice", lambda name, d, on_bytes: made.append(name))
    voiceprep.ensure_engine("natural", "sk", tmp_path, True)
    voiceprep.ensure_engine("natural", "en", tmp_path, True)
    voiceprep.ensure_engine("quick", "sk", tmp_path, True)
    assert made == ["omni", "kokoro", "sk_SK-lili-medium"]


def test_two_books_asking_for_the_same_download_fetch_it_once(monkeypatch, tmp_path):
    import threading
    import time

    installs = []

    def slow_install(directory, on_bytes):
        installs.append(1)
        time.sleep(0.2)
        (directory / "omnivoice").mkdir()
        (directory / "omnivoice" / ".complete").write_text("x")

    monkeypatch.setattr(voiceprep, "install_omni", slow_install)
    threads = [threading.Thread(target=voiceprep.ensure_engine,
                                args=("natural", "sk", tmp_path, True)) for _ in range(2)]
    [t.start() for t in threads]
    [t.join() for t in threads]
    assert installs == [1]


def test_throttled_drops_reports_inside_the_interval_but_never_the_last():
    now = [0.0]
    seen = []
    report = voiceprep.throttled(lambda done, total: seen.append(done), 1.0, clock=lambda: now[0])
    report(1, 10)
    now[0] = 0.5
    report(2, 10)
    now[0] = 1.2
    report(3, 10)
    now[0] = 1.3
    report(10, 10)
    assert seen == [1, 3, 10]


@pytest.mark.parametrize("problem", [OSError("No space left on device"),
                                     ValueError("bad listing"),
                                     __import__("urllib.error").error.URLError("offline")])
def test_a_first_install_that_cannot_finish_is_the_plain_download_error(monkeypatch, tmp_path, problem):
    def failing(directory, on_bytes):
        raise problem
    monkeypatch.setattr(voiceprep, "install_omni", failing)
    monkeypatch.setattr(voiceprep, "install_kokoro", failing)
    for language in ("sk", "en"):
        with pytest.raises(VoiceMissingError):
            voiceprep.ensure_engine("natural", language, tmp_path, True)


def test_stopping_a_download_is_not_turned_into_a_download_error(monkeypatch, tmp_path):
    class Stop(Exception):
        pass

    def stopped(directory, on_bytes):
        raise Stop()
    monkeypatch.setattr(voiceprep, "install_omni", stopped)
    with pytest.raises(Stop):
        voiceprep.ensure_engine("natural", "sk", tmp_path, True)
