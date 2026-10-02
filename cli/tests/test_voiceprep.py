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
