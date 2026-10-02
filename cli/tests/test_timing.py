import threading
from contextlib import contextmanager

import numpy as np
import pytest

from audiobookify.book import Book, Chapter
from audiobookify.chunking import chunk_text
from audiobookify.timing import (Latest, Superseded, estimate_book, fallback_factor,
                                 passage_for, request_estimates, work_seconds)
from audiobookify.voicechoice import KOKORO, OMNIVOICE


def test_work_scales_from_the_test_passage_to_the_whole_book():
    assert work_seconds(total_characters=100_000, test_characters=400, test_seconds=2.0) == 500.0


def test_a_book_shorter_than_the_passage_is_timed_whole():
    book = Book(title="T", author="A", language="sk",
                chapters=[Chapter(title="Jedna", text="Krátky text.")])
    assert passage_for(book, "sk") == "Krátky text."


def test_the_passage_is_whole_sentences_from_the_first_real_chapter():
    text = "Prvá veta je tu. " * 60
    book = Book(title="T", author="A", language="sk", chapters=[Chapter(title="Jedna", text=text)])
    passage = passage_for(book, "sk", limit=400)
    assert 0 < len(passage) <= 400 and passage.endswith(".")


def test_before_any_measurement_an_m5_is_quicker_than_an_m1():
    assert fallback_factor(OMNIVOICE, "Apple M5", 16) < fallback_factor(OMNIVOICE, "Apple M1", 16)
    assert fallback_factor(KOKORO, "Apple M5", 16) < fallback_factor(KOKORO, "Apple M1", 16)


def test_more_steps_cost_proportionally_more():
    assert fallback_factor(OMNIVOICE, "Apple M5", 32) == 2 * fallback_factor(OMNIVOICE, "Apple M5", 16)
    assert fallback_factor(KOKORO, "Apple M5", 32) == fallback_factor(KOKORO, "Apple M5", 16), "Kokoro has no steps"


# --- estimate_book, with fakes only ----------------------------------------

BOOK = Book(title="T", author="A", language="sk",
            chapters=[Chapter(title="Jedna", text="Prvá veta je tu. " * 60)])


class FakeClock:
    def __init__(self):
        self.now = 0.0

    def __call__(self):
        return self.now


class FakeSpeaker:
    def __init__(self, clock, seconds, log, choice):
        self.clock, self.seconds, self.log, self.choice = clock, seconds, log, choice

    def say_preset(self, text, preset):
        self.log.append((self.choice, text))
        if text != ".":
            self.clock.now += self.seconds
        return np.zeros(1, dtype=np.float32)


@pytest.fixture(autouse=True)
def _no_remembered_paces():
    from audiobookify import timing
    getattr(timing, "_forget_paces", lambda: None)()
    yield
    getattr(timing, "_forget_paces", lambda: None)()


def run(installed=lambda c, l, d: True, gpu=None, log=None, seconds=2.0, **extra):
    clock, log = FakeClock(), [] if log is None else log
    return list(estimate_book(
        BOOK, "sk", None, "normal", 16, None,
        build_speaker=lambda language, choice, d, dl, steps: _built(log, choice, FakeSpeaker(clock, seconds, log, choice)),
        gpu=gpu or (lambda choice, language: _free()),
        installed=installed, chip=lambda: "Apple M5", clock=clock, **extra))


def _built(log, choice, speaker):
    log.append((choice, "<build>"))
    return speaker


@contextmanager
def _free():
    yield True


def test_an_installed_voice_is_timed_and_scaled_to_the_book():
    results = run()
    assert [r["voice"] for r in results] == ["quick", "natural"]
    total = sum(len(c.text) for c in chunk_text(BOOK.chapters[0].text, language="sk"))
    passage = len(passage_for(BOOK, "sk"))
    expected = work_seconds(total, passage, 2.0)
    assert all(r["measured"] for r in results)
    assert results[0]["work_seconds"] == expected > 0


def test_a_voice_not_installed_is_guessed_from_the_chip():
    results = run(installed=lambda c, l, d: c == "quick")
    assert [r["measured"] for r in results] == [True, False]
    assert results[1]["work_seconds"] > 0


def test_the_voice_is_warmed_up_before_the_timed_passage():
    log = []
    run(log=log, voices=["quick"])
    assert [text for _c, text in log][1] == "."
    assert len(log) == 3


def test_only_the_asked_for_voices_are_estimated():
    assert [r["voice"] for r in run(voices=["quick"])] == ["quick"]


def test_a_voice_that_fails_to_time_falls_back_to_the_guess():
    def broken(language, choice, d, dl, steps):
        raise RuntimeError("no memory")
    clock = FakeClock()
    results = list(estimate_book(BOOK, "sk", None, "normal", 16, None, build_speaker=broken,
                                 gpu=lambda c, l: _free(), installed=lambda c, l, d: True,
                                 chip=lambda: "Apple M1", clock=clock))
    assert [r["measured"] for r in results] == [False, False]


def test_voices_that_need_no_gpu_are_estimated_first():
    entered = []

    @contextmanager
    def gpu(choice, language):
        entered.append(choice)
        yield True

    run(gpu=gpu)
    assert entered == ["quick", "natural"]


def test_the_omnivoice_estimate_never_waits_for_a_held_gpu(monkeypatch):
    from audiobookify import synth
    held = threading.Lock()
    monkeypatch.setattr(synth, "GPU", held)
    log, results, done = [], [], threading.Event()

    def go():
        results.extend(run(gpu=synth.gpu_if_free, log=log))
        done.set()

    held.acquire()
    try:
        threading.Thread(target=go, daemon=True).start()
        assert done.wait(2.0), "the natural estimate queued for the GPU"
    finally:
        held.release()
    assert {r["voice"]: r["reason"] for r in results} == {"quick": "measured", "natural": "busy"}
    assert not any(c == "natural" for c, _t in log), "natural was built while the GPU was busy"


def test_a_failed_timing_says_so_and_prints_the_traceback(capsys):
    def broken(language, choice, d, dl, steps):
        raise RuntimeError("out of memory")
    results = list(estimate_book(BOOK, "sk", None, "normal", 16, None, build_speaker=broken,
                                 gpu=lambda c, l: _free(), installed=lambda c, l, d: True,
                                 chip=lambda: "Apple M1", clock=FakeClock()))
    assert [(r["measured"], r["reason"]) for r in results] == [(False, "failed")] * 2
    assert "out of memory" in capsys.readouterr().err


def test_every_result_says_why_it_is_measured_or_not():
    reasons = {r["voice"]: r["reason"] for r in run(installed=lambda c, l, d: c == "quick")}
    assert reasons == {"quick": "measured", "natural": "not_installed"}


def _request_run(request, latest, token, log, gpu, results):  # noqa: D401
    clock = FakeClock()
    try:
        for r in request_estimates(
                BOOK, request, None, lambda: latest.check(token),
                build_speaker=lambda language, choice, d, dl, steps: _built(
                    log, (choice, request.get("id")), FakeSpeaker(clock, 1.0, log, (choice, request.get("id")))),
                gpu=gpu, installed=lambda c, l, d: True):
            results.append(r)
    except Superseded:
        results.append("superseded")


def test_every_event_carries_the_request_id():
    latest, results = Latest(), []
    _request_run({"id": "a1", "language": "sk"}, latest, latest.begin(), [], _gpu_free, results)
    assert [r["id"] for r in results] == ["a1", "a1"]


def _gpu_free(choice, language):
    return _free()


def test_a_newer_request_stops_the_older_one_before_it_builds_the_natural_voice():
    latest, log, results = Latest(), [], []
    token = latest.begin()
    clock = FakeClock()

    def build(language, choice, d, dl, steps):
        log.append(choice)
        latest.begin()  # a newer request arrives while quick is being timed
        return FakeSpeaker(clock, 1.0, [], choice)

    for r in request_estimates(BOOK, {"id": "A", "language": "sk"}, None,
                               lambda: latest.check(token), build_speaker=build,
                               gpu=_gpu_free, installed=lambda c, l, d: True):
        results.append(r)
    assert [r["voice"] for r in results] == ["quick"]
    assert log == ["quick"]


# --- a busy GPU never makes the estimate wait (R18) ---------------------------

@contextmanager
def _busy(choice, language):
    yield choice == "quick"


def test_while_a_natural_book_runs_the_natural_estimate_is_the_chip_guess_at_once():
    log = []
    results = {r["voice"]: r for r in run(gpu=_busy, log=log)}
    assert results["quick"]["reason"] == "measured"
    natural = results["natural"]
    assert (natural["measured"], natural["reason"]) == (False, "busy")
    total = sum(len(c.text) for c in chunk_text(BOOK.chapters[0].text, language="sk"))
    from audiobookify.timing import CHARACTERS_PER_AUDIO_SECOND
    assert natural["work_seconds"] == total / CHARACTERS_PER_AUDIO_SECOND * fallback_factor(OMNIVOICE, "Apple M5", 16)
    assert not any(c == "natural" for c, _t in log)


def test_a_busy_gpu_answers_with_the_last_measured_pace_for_that_voice():
    measured = {r["voice"]: r for r in run(seconds=3.0)}["natural"]["work_seconds"]
    busy = {r["voice"]: r for r in run(gpu=_busy)}["natural"]
    assert (busy["reason"], busy["measured"]) == ("busy", False)
    assert busy["work_seconds"] == pytest.approx(measured)


def test_a_pace_measured_at_other_steps_is_not_used():
    from audiobookify import timing
    timing.remember_pace("natural", "sk", 32, characters=100, seconds=1000.0)
    busy = {r["voice"]: r for r in run(gpu=_busy)}["natural"]
    assert busy["work_seconds"] < 1000.0


def test_a_finished_natural_book_teaches_the_busy_estimate():
    from audiobookify import timing
    timing.remember_pace("natural", "sk", 16, characters=100, seconds=50.0)
    total = sum(len(c.text) for c in chunk_text(BOOK.chapters[0].text, language="sk"))
    busy = {r["voice"]: r for r in run(gpu=_busy)}["natural"]
    assert busy["work_seconds"] == pytest.approx(total * 0.5)


def test_the_paces_known_for_the_current_steps_are_listed_for_the_phone():
    from audiobookify import timing
    timing._forget_paces()
    assert timing.known_paces(16) == {}
    timing.remember_pace("natural", "en", 16, characters=1000, seconds=20)
    timing.remember_pace("natural", "sk", 32, characters=1000, seconds=90)
    timing.remember_pace("quick", "sk", 16, characters=1000, seconds=1)
    assert timing.known_paces(16) == {"natural-en": 0.02, "quick-sk": 0.001}
    timing._forget_paces()

