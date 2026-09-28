import pytest

from audiobookify.synth import DEFAULT_SPEED, SPEED_PRESETS, resolve_speed


@pytest.mark.parametrize("preset", sorted(SPEED_PRESETS))
def test_every_preset_resolves_to_a_length_scale(preset):
    assert resolve_speed(preset) > 0


def test_presets_are_ordered_slower_to_faster():
    """Piper's length_scale is a duration multiplier, so slower means larger."""
    assert resolve_speed("slower") > resolve_speed("normal") > resolve_speed("faster")


def test_preset_names_are_case_insensitive_and_trimmed():
    assert resolve_speed("  Normal ") == resolve_speed("normal")


def test_unknown_preset_falls_back_to_the_default():
    assert resolve_speed("supersonic") == SPEED_PRESETS[DEFAULT_SPEED]


def test_no_model_or_engine_jargon_leaks_into_preset_names():
    """The reader never sees a voice ID, a model name or a scale factor."""
    banned = ("kokoro", "piper", "onnx", "mlx", "length_scale", "af_", "sk_SK")
    for name in SPEED_PRESETS:
        assert not any(token.lower() in name.lower() for token in banned)


# --- espeak data path -------------------------------------------------------
# espeak-ng holds its data dir in a fixed 160-byte buffer. Overflow it and the
# library silently reverts to a path compiled in on the wheel's build machine
# and produces no audio. Only reproducible in a bundled app, so it is pinned
# here rather than left to be rediscovered.

from pathlib import Path

from audiobookify.synth import ESPEAK_PATH_LIMIT, resolve_espeak_data_dir


def make_data_dir(root: Path) -> Path:
    root.mkdir(parents=True, exist_ok=True)
    (root / "phontab").write_bytes(b"x")
    return root


def test_limit_leaves_headroom_under_espeaks_buffer():
    assert ESPEAK_PATH_LIMIT < 160


def test_a_short_override_is_used(tmp_path, monkeypatch):
    data = make_data_dir(tmp_path / "esd")
    monkeypatch.setenv("AUDIOBOOKIFY_ESPEAK_DATA", str(data))
    assert resolve_espeak_data_dir() == data


def test_an_over_long_path_is_never_returned(tmp_path, monkeypatch):
    deep = tmp_path
    while len(str(deep)) <= ESPEAK_PATH_LIMIT + 40:
        deep = deep / "a-reasonably-long-directory-name"
    data = make_data_dir(deep / "espeak-ng-data")
    monkeypatch.setenv("AUDIOBOOKIFY_ESPEAK_DATA", str(data))

    resolved = resolve_espeak_data_dir()
    assert resolved is None or len(str(resolved)) <= ESPEAK_PATH_LIMIT


def test_an_over_long_path_is_mirrored_somewhere_short(tmp_path, monkeypatch):
    deep = tmp_path
    while len(str(deep)) <= ESPEAK_PATH_LIMIT + 40:
        deep = deep / "a-reasonably-long-directory-name"
    data = make_data_dir(deep / "espeak-ng-data")
    monkeypatch.setenv("AUDIOBOOKIFY_ESPEAK_DATA", str(data))
    monkeypatch.setenv("TMPDIR", str(tmp_path / "short"))
    (tmp_path / "short").mkdir(parents=True, exist_ok=True)
    monkeypatch.setattr("audiobookify.synth.VOICE_DIR", tmp_path / "short" / "voices")

    resolved = resolve_espeak_data_dir()
    assert resolved is not None
    assert len(str(resolved)) <= ESPEAK_PATH_LIMIT
    assert (resolved / "phontab").is_file()


def test_a_nonexistent_override_is_ignored(tmp_path, monkeypatch):
    monkeypatch.setenv("AUDIOBOOKIFY_ESPEAK_DATA", str(tmp_path / "nope"))
    resolved = resolve_espeak_data_dir()
    assert resolved is None or resolved != tmp_path / "nope"


# --- how long the silence after a chunk should be ----------------------------

from audiobookify.chunking import Chunk
from audiobookify.synth import (PAUSE_AFTER_PARAGRAPH, PAUSE_AFTER_SENTENCE,
                                PAUSE_AFTER_TITLE, PAUSE_MID_SENTENCE,
                                pause_after)


def test_a_chapter_title_gets_the_longest_beat():
    assert pause_after(Chunk("Prvá kapitola."), is_title=True) == PAUSE_AFTER_TITLE


def test_the_end_of_a_paragraph_is_a_longer_rest_than_the_end_of_a_sentence():
    paragraph = pause_after(Chunk("It ended.", ends_paragraph=True))
    sentence = pause_after(Chunk("It ended."))
    assert paragraph == PAUSE_AFTER_PARAGRAPH
    assert sentence == PAUSE_AFTER_SENTENCE
    assert paragraph > sentence


def test_a_chunk_that_stops_mid_sentence_barely_pauses_at_all():
    """The one case where a real pause is a mistake: the thought is unfinished,
    and a full stop's worth of silence in the middle of it is a stumble."""
    unfinished = pause_after(Chunk("she walked on and on and", ends_sentence=False))
    assert unfinished == PAUSE_MID_SENTENCE
    assert unfinished < PAUSE_AFTER_SENTENCE


def test_every_pause_is_a_real_length_of_time():
    for chunk in (Chunk("a."), Chunk("a.", ends_paragraph=True),
                  Chunk("a", ends_sentence=False)):
        assert 0.0 < pause_after(chunk) < 2.0
