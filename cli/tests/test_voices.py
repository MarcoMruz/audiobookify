"""The offline promise, tested.

These never touch the network: `download_voice` is monkeypatched so we can
assert exactly when it would and would not be called.
"""

import io

import pytest

from audiobookify import voices
from audiobookify.errors import VoiceMissingError
from audiobookify.voices import (UpdateStatus, check_for_updates, describe,
                                 ensure_voice, is_installed, list_installed,
                                 voice_for_language)


def install(directory, name, model_bytes=b"onnx-model"):
    directory.mkdir(parents=True, exist_ok=True)
    (directory / f"{name}.onnx").write_bytes(model_bytes)
    (directory / f"{name}.onnx.json").write_text("{}")


def test_slovak_maps_to_the_only_slovak_voice_that_exists():
    assert voice_for_language("sk") == "sk_SK-lili-medium"


def test_unknown_language_falls_back_rather_than_crashing():
    assert voice_for_language("de") == voice_for_language("en")


def test_a_voice_needs_both_files_to_count_as_installed(tmp_path):
    (tmp_path / "x.onnx").write_bytes(b"model")
    assert not describe("x", tmp_path).is_installed
    (tmp_path / "x.onnx.json").write_text("{}")
    assert describe("x", tmp_path).is_installed


def test_list_installed_is_empty_when_nothing_is_downloaded(tmp_path):
    assert list_installed(tmp_path / "nothing-here") == []


def test_list_installed_reports_complete_voices_only(tmp_path):
    install(tmp_path, "sk_SK-lili-medium")
    (tmp_path / "half.onnx").write_bytes(b"model")  # no config alongside
    assert list_installed(tmp_path) == ["sk_SK-lili-medium"]


def test_ensure_voice_does_not_download_when_already_present(tmp_path, monkeypatch):
    install(tmp_path, "sk_SK-lili-medium")

    def fail(*args, **kwargs):
        raise AssertionError("download attempted for a voice already on disk")

    monkeypatch.setattr(voices, "download_voice", fail)
    assert ensure_voice("sk_SK-lili-medium", tmp_path).is_installed


def test_ensure_voice_downloads_when_missing(tmp_path, monkeypatch):
    calls = []

    def fake_download(name, directory, on_progress=None):
        calls.append(name)
        install(directory, name)

    monkeypatch.setattr(voices, "download_voice", fake_download)
    assert ensure_voice("sk_SK-lili-medium", tmp_path).is_installed
    assert calls == ["sk_SK-lili-medium"]


def test_offline_mode_refuses_to_reach_for_the_network(tmp_path, monkeypatch):
    def fail(*args, **kwargs):
        raise AssertionError("network touched while offline")

    monkeypatch.setattr(voices, "download_voice", fail)
    with pytest.raises(VoiceMissingError) as caught:
        ensure_voice("sk_SK-lili-medium", tmp_path, allow_download=False)
    assert "voice" in caught.value.message.lower()
    assert caught.value.suggestion


def test_offline_mode_still_works_when_the_voice_is_present(tmp_path):
    """The whole point: no connection, but conversion goes ahead."""
    install(tmp_path, "sk_SK-lili-medium")
    assert ensure_voice("sk_SK-lili-medium", tmp_path, allow_download=False).is_installed


def test_update_check_reports_offline_instead_of_raising(tmp_path, monkeypatch):
    install(tmp_path, "sk_SK-lili-medium")
    monkeypatch.setattr(voices, "_fetch_catalogue", lambda: None)

    status = check_for_updates(tmp_path, wanted=("sk_SK-lili-medium",))
    assert isinstance(status, UpdateStatus)
    assert status.offline and not status.checked


def test_update_check_flags_a_republished_voice(tmp_path, monkeypatch):
    install(tmp_path, "sk_SK-lili-medium", model_bytes=b"old")
    monkeypatch.setattr(voices, "_fetch_catalogue", lambda: {
        "sk_SK-lili-medium": {"files": {"sk/sk_SK-lili-medium.onnx": {"size_bytes": 999}}}
    })

    status = check_for_updates(tmp_path, wanted=("sk_SK-lili-medium",))
    assert status.checked and not status.offline
    assert status.outdated == ("sk_SK-lili-medium",)
    assert status.has_work


def test_update_check_is_quiet_when_sizes_match(tmp_path, monkeypatch):
    install(tmp_path, "sk_SK-lili-medium", model_bytes=b"12345")
    monkeypatch.setattr(voices, "_fetch_catalogue", lambda: {
        "sk_SK-lili-medium": {"files": {"sk/sk_SK-lili-medium.onnx": {"size_bytes": 5}}}
    })

    status = check_for_updates(tmp_path, wanted=("sk_SK-lili-medium",))
    assert status.outdated == () and not status.has_work


def test_update_check_reports_a_voice_that_was_never_installed(tmp_path, monkeypatch):
    monkeypatch.setattr(voices, "_fetch_catalogue", lambda: {})
    status = check_for_updates(tmp_path, wanted=("sk_SK-lili-medium",))
    assert status.missing == ("sk_SK-lili-medium",)


def test_a_truncated_download_is_rejected(tmp_path, monkeypatch):
    """A partial voice would fail at synthesis time, long after the real cause."""
    class Short(io.BytesIO):
        headers = {"Content-Length": "9999"}   # promises far more than it sends
        def __enter__(self): return self
        def __exit__(self, *exc): return False

    monkeypatch.setattr(voices, "urlopen", lambda *a, **k: Short(b"partial"))
    with pytest.raises(VoiceMissingError):
        voices.download_voice("sk_SK-lili-medium", tmp_path)
    assert not is_installed("sk_SK-lili-medium", tmp_path)
    assert list(tmp_path.glob("*.part")) == []


# --- download progress -------------------------------------------------------
# The voice is ~63 MB and only downloads once, but that once is the very first
# thing a new user sees. An indeterminate spinner gives them no way to tell a
# slow download from a hung app.

from audiobookify.voices import download_voice, voice_urls


class FakeResponse(io.BytesIO):
    def __init__(self, payload: bytes, length: bool = True):
        super().__init__(payload)
        self.headers = {"Content-Length": str(len(payload))} if length else {}

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.close()
        return False


def fake_urlopen(payloads):
    """Serve each requested URL from `payloads`, keyed by filename suffix."""
    def opener(url, *args, **kwargs):
        for suffix, payload in payloads.items():
            if suffix in url:
                return FakeResponse(payload)
        raise AssertionError(f"unexpected url: {url}")
    return opener


def test_voice_urls_are_built_from_pipers_own_pattern():
    urls = dict(voice_urls("sk_SK-lili-medium"))
    assert set(urls) == {"sk_SK-lili-medium.onnx", "sk_SK-lili-medium.onnx.json"}
    for url in urls.values():
        assert url.startswith("https://")
        assert "sk/sk_SK/lili/medium" in url


def test_an_unparseable_voice_name_is_reported_not_guessed():
    with pytest.raises(VoiceMissingError):
        voice_urls("nonsense")


def test_the_model_is_fetched_before_the_config(monkeypatch, tmp_path):
    """The .onnx is >99% of the bytes, so it must drive the bar. Fetching the
    tiny config first would sit at 0% and then jump."""
    order = []

    def opener(url, *args, **kwargs):
        order.append(".onnx.json" if url.split("?")[0].endswith(".json") else ".onnx")
        return FakeResponse(b"x" * 100)

    monkeypatch.setattr(voices, "urlopen", opener)
    download_voice("sk_SK-lili-medium", tmp_path)
    assert order == [".onnx", ".onnx.json"]


def test_progress_is_reported_and_reaches_one(monkeypatch, tmp_path):
    monkeypatch.setattr(voices, "urlopen", fake_urlopen({
        ".onnx.json": b"{}",
        ".onnx": b"m" * (256 * 1024),
    }))

    seen = []
    download_voice("sk_SK-lili-medium", tmp_path,
                   on_progress=lambda done, total: seen.append((done, total)))

    assert seen, "no progress was reported"
    fractions = [done / total for done, total in seen if total]
    assert fractions == sorted(fractions), "progress went backwards"
    assert fractions[-1] == pytest.approx(1.0)


def test_progress_tracks_the_model_only_so_the_bar_never_resets(monkeypatch, tmp_path):
    """Reporting the tiny config as a second range would send a full bar back
    to zero for a fraction of a second, which reads as the download restarting."""
    size = 300 * 1024
    monkeypatch.setattr(voices, "urlopen", fake_urlopen({
        ".onnx.json": b"{}", ".onnx": b"m" * size,
    }))
    seen = []
    download_voice("sk_SK-lili-medium", tmp_path,
                   on_progress=lambda done, total: seen.append((done, total)))
    assert all(total == size for _done, total in seen if total)
    assert seen[-1] == (size, size)


def test_a_server_without_content_length_still_downloads(monkeypatch, tmp_path):
    def opener(url, *args, **kwargs):
        return FakeResponse(b"m" * 4096, length=False)

    monkeypatch.setattr(voices, "urlopen", opener)
    seen = []
    download_voice("sk_SK-lili-medium", tmp_path,
                   on_progress=lambda done, total: seen.append((done, total)))
    assert is_installed("sk_SK-lili-medium", tmp_path)
    assert all(total is None for _done, total in seen)


def test_both_files_land_on_disk(monkeypatch, tmp_path):
    monkeypatch.setattr(voices, "urlopen", fake_urlopen({
        ".onnx.json": b'{"a":1}', ".onnx": b"model-bytes",
    }))
    download_voice("sk_SK-lili-medium", tmp_path)
    assert (tmp_path / "sk_SK-lili-medium.onnx").read_bytes() == b"model-bytes"
    assert (tmp_path / "sk_SK-lili-medium.onnx.json").read_bytes() == b'{"a":1}'


def test_a_download_that_dies_midway_leaves_nothing_behind(monkeypatch, tmp_path):
    def opener(url, *args, **kwargs):
        raise OSError("connection reset")

    monkeypatch.setattr(voices, "urlopen", opener)
    with pytest.raises(VoiceMissingError):
        download_voice("sk_SK-lili-medium", tmp_path)
    assert not (tmp_path / "sk_SK-lili-medium.onnx").exists()
    assert list(tmp_path.glob("*.part")) == []
