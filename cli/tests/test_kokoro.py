import numpy as np
import pytest

from audiobookify.errors import VoiceMissingError
from audiobookify.kokoro import KOKORO_FILES, KOKORO_SIZES, KokoroSpeaker, install_kokoro, is_kokoro_installed


class FakeKokoro:
    def __init__(self):
        self.calls = []

    def create(self, text, voice, speed, lang):
        self.calls.append(dict(text=text, voice=voice, speed=speed, lang=lang))
        return np.ones(2400, dtype=np.float32) * 0.2, 24000


def fake_download(url, destination, on_progress=None):
    destination.write_bytes(b"x" * 10)
    if on_progress:
        on_progress(10, 10)


def sized_download(url, destination, on_progress=None):
    size = KOKORO_SIZES[destination.name]
    destination.write_bytes(b"x")
    if on_progress:
        on_progress(size // 2, size)
        on_progress(size, size)


def test_both_files_are_fetched_with_one_steady_progress(tmp_path):
    seen = []
    install_kokoro(tmp_path, on_bytes=lambda d, t: seen.append((d, t)), download=sized_download)
    assert is_kokoro_installed(tmp_path)
    assert set(KOKORO_FILES) == {"kokoro-v1.0.onnx", "voices-v1.0.bin"}
    total = sum(KOKORO_SIZES.values())
    assert seen[-1] == (total, total)
    assert {t for _d, t in seen} == {total}
    fractions = [d / t for d, t in seen]
    assert fractions == sorted(fractions)


def test_progress_counts_only_the_file_still_missing(tmp_path):
    (tmp_path / "kokoro").mkdir()
    (tmp_path / "kokoro" / "kokoro-v1.0.onnx").write_bytes(b"x")
    seen = []
    install_kokoro(tmp_path, on_bytes=lambda d, t: seen.append((d, t)), download=sized_download)
    missing = KOKORO_SIZES["voices-v1.0.bin"]
    assert seen[-1] == (missing, missing)
    assert {t for _d, t in seen} == {missing}


def test_files_already_there_are_not_fetched_again(tmp_path):
    install_kokoro(tmp_path, download=fake_download)
    fetched = []
    install_kokoro(tmp_path, download=lambda *args: fetched.append(args))
    assert fetched == []


def test_english_is_read_in_the_chosen_voice_and_speed(tmp_path):
    install_kokoro(tmp_path, download=fake_download)
    fake = FakeKokoro()
    speaker = KokoroSpeaker(tmp_path, load=lambda _dir: fake)
    samples = speaker.say_preset("Hello there.", "faster")
    assert fake.calls[-1]["voice"] == "af_heart" and fake.calls[-1]["lang"] == "en-us"
    assert fake.calls[-1]["speed"] > 1.0
    assert samples.dtype == np.float32 and speaker.sample_rate == 24000


def test_without_the_download_it_says_so_plainly(tmp_path):
    with pytest.raises(VoiceMissingError) as caught:
        KokoroSpeaker(tmp_path, load=lambda _d: FakeKokoro())
    error = caught.value
    assert "download" in (error.message + " " + error.suggestion).lower()
