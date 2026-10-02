import io
import json
import threading

import numpy as np
import pytest

from audiobookify import synth
from audiobookify.errors import VoiceMissingError
from audiobookify.sidecar import Sidecar
from audiobookify.voicechoice import EXPRESSIVE, NATURAL, QUICK


def builders(monkeypatch, made):
    monkeypatch.setattr(synth.Speaker, "for_language", classmethod(
        lambda cls, lang, d, allow_download=True, on_progress=None: made.append(("piper", lang)) or "piper"))
    monkeypatch.setattr(synth, "_kokoro_speaker", lambda d: made.append(("kokoro",)) or "kokoro")
    monkeypatch.setattr(synth, "_omni_speaker", lambda lang, d, steps: made.append(("omni", lang, steps)) or "omni")


def test_each_choice_is_built_from_its_engine(monkeypatch, tmp_path):
    made = []
    builders(monkeypatch, made)
    assert synth.speaker_for("sk", NATURAL, tmp_path, True, 16) == "omni"
    assert synth.speaker_for("en", NATURAL, tmp_path, True, 16) == "kokoro"
    assert synth.speaker_for("en", EXPRESSIVE, tmp_path, True, 32) == "omni"
    assert synth.speaker_for("sk", QUICK, tmp_path, True, 16) == "piper"
    assert made == [("omni", "sk", 16), ("kokoro",), ("omni", "en", 32), ("piper", "sk")]


def test_only_omnivoice_waits_for_the_gpu():
    assert isinstance(synth.GPU, type(threading.Lock()))
    assert synth.uses_gpu(NATURAL, "sk") and synth.uses_gpu(EXPRESSIVE, "en")
    assert not synth.uses_gpu(NATURAL, "en") and not synth.uses_gpu(QUICK, "sk")


def test_a_quick_book_never_touches_the_gpu_lock():
    with synth.GPU:
        with synth.gpu_turn(QUICK, "sk"):
            pass


def test_an_omnivoice_book_says_it_is_waiting_only_when_the_gpu_is_busy():
    waited = []
    with synth.gpu_turn(NATURAL, "sk", on_wait=lambda: waited.append(1)):
        pass
    assert waited == []

    synth.GPU.acquire()
    started = threading.Event()

    def other_book():
        with synth.gpu_turn(NATURAL, "sk", on_wait=lambda: (waited.append(1), started.set())):
            pass

    thread = threading.Thread(target=other_book)
    thread.start()
    assert started.wait(5)
    synth.GPU.release()
    thread.join(5)
    assert waited == [1]
    assert synth.GPU.acquire(blocking=False)
    synth.GPU.release()


def test_the_gpu_is_released_when_the_book_inside_fails():
    with pytest.raises(RuntimeError):
        with synth.gpu_turn(NATURAL, "sk"):
            raise RuntimeError("stopped")
    assert synth.GPU.acquire(blocking=False)
    synth.GPU.release()


class StoppingSpeaker:
    """Asks the board to cancel its own job the first time it is asked to speak."""
    sample_rate = 24000
    name = "fake"

    def __init__(self, cancel):
        self._cancel = cancel

    def say_preset(self, text, preset):
        self._cancel()
        return np.zeros(100, dtype=np.float32)


def test_a_cancelled_natural_slovak_book_lets_go_of_the_gpu(monkeypatch, tmp_path):
    book = tmp_path / "kniha.md"
    book.write_text("# Kapitola\n\nDobrý deň. Toto je veta, ktorá sa číta nahlas.\n")
    sidecar = Sidecar(out=io.StringIO(), voice_dir=tmp_path / "voices", workers=1)
    job = sidecar._board.add(source=str(book), output_dir=str(tmp_path / "out"),
                             language="sk", voice="natural")
    monkeypatch.setattr(Sidecar, "_speaker",
                        lambda self, *args, **kwargs: StoppingSpeaker(lambda: self._board.cancel(job.id)))
    monkeypatch.setattr("audiobookify.sidecar.ensure_engine", lambda *args, **kwargs: None)

    sidecar._run_job(job)

    assert job.state == "cancelled"
    assert job.voice == "natural"
    assert synth.GPU.acquire(blocking=False)
    synth.GPU.release()


def test_a_job_carries_the_voice_she_chose(tmp_path):
    sidecar = Sidecar(out=io.StringIO(), voice_dir=tmp_path, workers=1)
    sidecar._convert({"input": "x.epub", "voice": "quick", "natural_steps": 8})
    sidecar._convert({"input": "y.epub"})
    jobs = {job.source: job for job in sidecar._board.all()}
    assert (jobs["x.epub"].voice, jobs["x.epub"].natural_steps) == ("quick", 8)
    assert (jobs["y.epub"].voice, jobs["y.epub"].natural_steps) == ("natural", 16)


def test_prepare_fetches_the_chosen_voices_and_says_which(monkeypatch, tmp_path):
    out = io.StringIO()
    sidecar = Sidecar(out=out, voice_dir=tmp_path, workers=1)

    def fake_ensure(choice, language, voice_dir, allow_download, on_bytes=None):
        on_bytes(50, 100)
        on_bytes(100, 100)

    monkeypatch.setattr("audiobookify.sidecar.ensure_engine", fake_ensure)
    sidecar._prepare({"voices": [{"language": "sk", "voice": "natural"}]})
    events = [json.loads(line) for line in out.getvalue().splitlines()]
    kinds = [(e["event"], e.get("voice"), e.get("fraction")) for e in events
             if e["event"] in ("preparing", "prepared")]
    assert kinds[0] == ("preparing", "natural", None)
    assert ("preparing", "natural", 1.0) in kinds
    assert kinds[-1] == ("prepared", "natural", None)
    assert [e for e in events if e["event"] == "status"][0]["voices"]["sk"][0]["voice"] == "natural"


def test_a_book_cancelled_while_waiting_for_the_gpu_stops_at_once(monkeypatch, tmp_path):
    import time

    book = tmp_path / "kniha.md"
    book.write_text("# Kapitola\n\nDobrý deň. Toto je veta, ktorá sa číta nahlas.\n")
    sidecar = Sidecar(out=io.StringIO(), voice_dir=tmp_path / "voices", workers=1)
    job = sidecar._board.add(source=str(book), output_dir=str(tmp_path / "out"),
                             language="sk", voice="natural")
    built = []
    monkeypatch.setattr(Sidecar, "_speaker", lambda self, *a, **k: built.append(1))
    monkeypatch.setattr("audiobookify.sidecar.ensure_engine", lambda *a, **k: None)

    synth.GPU.acquire()
    try:
        thread = threading.Thread(target=sidecar._run_job, args=(job,))
        thread.start()
        deadline = time.monotonic() + 5
        while "Waiting" not in job.message and time.monotonic() < deadline:
            time.sleep(0.02)
        assert "Waiting for the other book" in job.message
        sidecar._board.cancel(job.id)
        thread.join(2)
        assert not thread.is_alive(), "still waiting on the other book's GPU turn"
        assert job.state == "cancelled" and built == []
        assert not synth.GPU.acquire(blocking=False), "the other book still holds it"
    finally:
        synth.GPU.release()


def _natural_job(tmp_path, sidecar):
    book = tmp_path / "kniha.md"
    book.write_text("# Kapitola\n\nDobrý deň. Toto je veta, ktorá sa číta nahlas.\n")
    return sidecar._board.add(source=str(book), output_dir=str(tmp_path / "out"),
                              language="sk", voice="natural")


def test_a_first_natural_download_moves_the_job_bar(monkeypatch, tmp_path):
    sidecar = Sidecar(out=io.StringIO(), voice_dir=tmp_path / "voices", workers=1)
    job = _natural_job(tmp_path, sidecar)
    seen = []

    def downloading(choice, language, voice_dir, allow_download, on_bytes=None):
        on_bytes(500, 1000)
        seen.append((job.fraction, job.message))
        raise VoiceMissingError()

    monkeypatch.setattr("audiobookify.sidecar.ensure_engine", downloading)
    sidecar._run_job(job)
    assert seen == [(0.5, "Getting the voice ready, 50%")]


def test_stop_during_the_first_download_stops_the_book(monkeypatch, tmp_path):
    sidecar = Sidecar(out=io.StringIO(), voice_dir=tmp_path / "voices", workers=1)
    job = _natural_job(tmp_path, sidecar)
    carried_on = []

    def downloading(choice, language, voice_dir, allow_download, on_bytes=None):
        on_bytes(100, 1000)
        sidecar._board.cancel(job.id)
        on_bytes(200, 1000)
        carried_on.append(1)

    monkeypatch.setattr("audiobookify.sidecar.ensure_engine", downloading)
    sidecar._run_job(job)
    assert job.state == "cancelled"
    assert carried_on == [], "the download kept going after Stop"


def test_a_natural_book_stops_saying_it_waits_once_its_turn_comes(monkeypatch, tmp_path):
    import time

    sidecar = Sidecar(out=io.StringIO(), voice_dir=tmp_path / "voices", workers=1)
    job = _natural_job(tmp_path, sidecar)
    at_build = []

    def build(self, *args, **kwargs):
        at_build.append(job.message)
        return StoppingSpeaker(lambda: self._board.cancel(job.id))

    monkeypatch.setattr(Sidecar, "_speaker", build)
    monkeypatch.setattr("audiobookify.sidecar.ensure_engine", lambda *a, **k: None)
    synth.GPU.acquire()
    thread = threading.Thread(target=sidecar._run_job, args=(job,))
    thread.start()
    deadline = time.monotonic() + 5
    while "Waiting" not in job.message and time.monotonic() < deadline:
        time.sleep(0.02)
    synth.GPU.release()
    thread.join(5)
    assert at_build and "Waiting" not in at_build[0]


class QuietSpeaker:
    sample_rate = 24000
    name = "fake"

    def say_preset(self, text, preset):
        return np.zeros(10, dtype=np.float32)


def test_a_finished_natural_book_is_remembered_for_the_next_busy_estimate(monkeypatch, tmp_path):
    from audiobookify import timing

    timing._forget_paces()
    sidecar = Sidecar(out=io.StringIO(), voice_dir=tmp_path / "voices", workers=1)
    job = _natural_job(tmp_path, sidecar)
    monkeypatch.setattr(Sidecar, "_speaker", lambda self, *a, **k: QuietSpeaker())
    monkeypatch.setattr("audiobookify.sidecar.ensure_engine", lambda *a, **k: None)
    monkeypatch.setattr("audiobookify.sidecar.write_outputs", lambda *a, **k: [tmp_path / "out"])
    sidecar._run_job(job)
    assert job.state == "done", job.error
    assert timing.known_pace("natural", "sk", 16) is not None
    timing._forget_paces()


def _statuses(out):
    return [e for e in map(json.loads, out.getvalue().splitlines()) if e["event"] == "status"]


def test_a_voice_downloaded_inside_a_job_is_announced_as_installed(monkeypatch, tmp_path):
    out = io.StringIO()
    voices = tmp_path / "voices"
    sidecar = Sidecar(out=out, voice_dir=voices, workers=1)
    job = _natural_job(tmp_path, sidecar)

    def installing(choice, language, voice_dir, allow_download, on_bytes=None):
        (voice_dir / "omnivoice").mkdir(parents=True)
        (voice_dir / "omnivoice" / ".complete").write_text("x")

    monkeypatch.setattr("audiobookify.sidecar.ensure_engine", installing)
    monkeypatch.setattr(Sidecar, "_speaker",
                        lambda self, *a, **k: StoppingSpeaker(lambda: self._board.cancel(job.id)))
    sidecar._run_job(job)
    statuses = _statuses(out)
    assert len(statuses) == 1
    assert next(v for v in statuses[0]["voices"]["sk"] if v["voice"] == "natural")["installed"]


def test_a_voice_already_there_sends_no_extra_status(monkeypatch, tmp_path):
    out = io.StringIO()
    voices = tmp_path / "voices"
    (voices / "omnivoice").mkdir(parents=True)
    (voices / "omnivoice" / ".complete").write_text("x")
    sidecar = Sidecar(out=out, voice_dir=voices, workers=1)
    job = _natural_job(tmp_path, sidecar)
    monkeypatch.setattr("audiobookify.sidecar.ensure_engine", lambda *a, **k: None)
    monkeypatch.setattr(Sidecar, "_speaker",
                        lambda self, *a, **k: StoppingSpeaker(lambda: self._board.cancel(job.id)))
    sidecar._run_job(job)
    assert _statuses(out) == []


def _events(out):
    return [json.loads(line) for line in out.getvalue().splitlines()]


def test_an_estimate_that_cannot_read_the_book_never_becomes_a_screen_error(tmp_path):
    out = io.StringIO()
    sidecar = Sidecar(out=out, voice_dir=tmp_path / "voices", workers=1)
    bad = tmp_path / "notes.txt"
    bad.write_text("hello")
    sidecar._run_estimate({"input": str(bad), "language": "sk", "id": "r9"}, sidecar._latest.begin())
    events = _events(out)
    assert [e["event"] for e in events] == ["estimate_error"]
    assert events[0]["id"] == "r9" and events[0]["message"]


def test_an_unexpected_estimate_failure_is_reported_to_the_cards(monkeypatch, tmp_path):
    out = io.StringIO()
    sidecar = Sidecar(out=out, voice_dir=tmp_path / "voices", workers=1)

    def broken(*args, **kwargs):
        raise RuntimeError("boom")

    monkeypatch.setattr("audiobookify.sidecar.request_estimates", broken)
    book = tmp_path / "kniha.md"
    book.write_text("# Kapitola\n\nDobrý deň.\n")
    sidecar._run_estimate({"input": str(book), "id": "r1"}, sidecar._latest.begin())
    assert [(e["event"], e["id"]) for e in _events(out)] == [("estimate_error", "r1")]
