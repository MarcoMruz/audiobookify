import threading

import numpy as np
import pytest

from audiobookify.errors import VoiceMissingError
from audiobookify import omni
from audiobookify.omni import DESIGN, OmniSpeaker


class FakeModel:
    sampling_rate = 24000

    def __init__(self):
        self.calls = []

    def generate(self, text, language=None, instruct=None, voice_clone_prompt=None,
                 num_step=None, speed=None, **kwargs):
        self.calls.append(dict(text=text, language=language, instruct=instruct,
                               prompt=voice_clone_prompt, steps=num_step, speed=speed, **kwargs))
        return [np.ones(2400, dtype=np.float32) * 0.1]

    def create_voice_clone_prompt(self, ref_audio, ref_text):
        return ("prompt", ref_text)


@pytest.fixture(autouse=True)
def fresh_model():
    omni._reset_shared()
    yield
    omni._reset_shared()


def make(tmp_path, steps=16, model=None):
    model = model or FakeModel()
    (tmp_path / "omnivoice").mkdir(exist_ok=True)
    (tmp_path / "omnivoice" / ".complete").write_text("x")
    return OmniSpeaker("sk", tmp_path, steps=steps, load_model=lambda _dir: model), model


def test_the_narrator_is_designed_once_and_kept(tmp_path):
    speaker, model = make(tmp_path)
    assert model.calls[0]["instruct"] == DESIGN["sk"]
    assert (tmp_path / "omnivoice" / "reference-sk.wav").exists()
    omni._reset_shared()
    again, model2 = make(tmp_path)
    assert all(call["instruct"] is None for call in model2.calls), "the kept narrator is reused"


def test_every_chunk_is_spoken_by_the_same_narrator_at_the_chosen_steps(tmp_path):
    speaker, model = make(tmp_path, steps=32)
    samples = speaker.say("Dobrý deň.", "normal")
    call = model.calls[-1]
    assert call["prompt"] is not None and call["instruct"] is None
    assert call["steps"] == 32 and call["language"] == "sk"
    assert samples.dtype == np.float32 and len(samples) == 2400
    assert speaker.sample_rate == 24000


def test_our_own_pauses_are_the_only_silence(tmp_path):
    speaker, model = make(tmp_path)
    speaker.say("Dobrý deň.", "normal")
    assert model.calls[-1]["pad_duration"] == 0.0


def test_without_the_download_it_says_so_plainly(tmp_path):
    with pytest.raises(VoiceMissingError) as raised:
        OmniSpeaker("sk", tmp_path, steps=16, load_model=lambda _d: FakeModel())
    error = raised.value
    assert "download" in (error.message + " " + error.suggestion).lower()


def test_speakers_in_different_threads_share_one_model_and_keep_their_own_steps(tmp_path):
    (tmp_path / "omnivoice").mkdir()
    (tmp_path / "omnivoice" / ".complete").write_text("x")
    model, loads, built = FakeModel(), [], []

    def load(_dir):
        loads.append(1)
        return model

    def build(language, steps):
        built.append(OmniSpeaker(language, tmp_path, steps=steps, load_model=load))

    threads = [threading.Thread(target=build, args=args) for args in (("sk", 16), ("en", 32))]
    [t.start() for t in threads]
    [t.join() for t in threads]
    assert len(loads) == 1
    for speaker in built:
        speaker.say("Hello.", "normal")
        assert model.calls[-1]["steps"] == speaker.steps
        assert model.calls[-1]["language"] == speaker.language
    assert {s.steps for s in built} == {16, 32}
