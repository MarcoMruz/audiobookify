import threading
from contextlib import contextmanager

import numpy as np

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


def run(installed=lambda c, l, d: True, gpu=None, log=None, seconds=2.0, **extra):
    clock, log = FakeClock(), [] if log is None else log
    return list(estimate_book(
        BOOK, "sk", None, "normal", 16, None,
        build_speaker=lambda language, choice, d, dl, steps: _built(log, choice, FakeSpeaker(clock, seconds, log, choice)),
        gpu=gpu or (lambda choice, language, check=None: _nothing()),
        installed=installed, chip=lambda: "Apple M5", clock=clock, **extra))


def _built(log, choice, speaker):
    log.append((choice, "<build>"))
    return speaker


@contextmanager
def _nothing():
    yield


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
                                 gpu=lambda c, l, check=None: _nothing(), installed=lambda c, l, d: True,
                                 chip=lambda: "Apple M1", clock=clock))
    assert [r["measured"] for r in results] == [False, False]


def test_voices_that_need_no_gpu_are_estimated_first():
    entered = []

    @contextmanager
    def gpu(choice, language, check=None):
        entered.append(choice)
        yield

    run(gpu=gpu)
    assert entered == ["quick", "natural"]


def test_the_omnivoice_estimate_goes_through_the_real_gpu_turn(monkeypatch):
    from audiobookify import synth
    held = threading.Lock()
    monkeypatch.setattr(synth, "GPU", held)
    log, done = [], threading.Event()

    def go():
        run(gpu=synth.gpu_turn, log=log)
        done.set()

    held.acquire()
    worker = threading.Thread(target=go)
    worker.start()
    assert not done.wait(1.0), "the natural estimate should wait for the held GPU"
    assert any(c == "quick" and t != "." for c, t in log), "quick should not wait for the GPU"
    assert not any(c == "natural" for c, _t in log), "natural built or ran before its turn"
    held.release()
    assert done.wait(5.0)
    worker.join()
    assert any(c == "natural" and t != "." and t != "<build>" for c, t in log)


def test_a_failed_timing_says_so_and_prints_the_traceback(capsys):
    def broken(language, choice, d, dl, steps):
        raise RuntimeError("out of memory")
    results = list(estimate_book(BOOK, "sk", None, "normal", 16, None, build_speaker=broken,
                                 gpu=lambda c, l, check=None: _nothing(), installed=lambda c, l, d: True,
                                 chip=lambda: "Apple M1", clock=FakeClock()))
    assert [(r["measured"], r["reason"]) for r in results] == [(False, "failed")] * 2
    assert "out of memory" in capsys.readouterr().err


def test_every_result_says_why_it_is_measured_or_not():
    reasons = {r["voice"]: r["reason"] for r in run(installed=lambda c, l, d: c == "quick")}
    assert reasons == {"quick": "measured", "natural": "not_installed"}


def _request_run(request, latest, token, log, gpu, results):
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


def _gpu_free(choice, language, check=None):
    return _nothing()


def test_a_newer_request_stops_the_older_one_before_it_builds_the_natural_voice(monkeypatch):
    from audiobookify import synth
    held = threading.Lock()
    monkeypatch.setattr(synth, "GPU", held)
    latest, log, a_results, b_results = Latest(), [], [], []
    held.acquire()
    token_a = latest.begin()
    a = threading.Thread(target=_request_run, args=(
        {"id": "A", "language": "sk"}, latest, token_a, log, synth.gpu_turn, a_results))
    a.start()
    token_b = latest.begin()
    b = threading.Thread(target=_request_run, args=(
        {"id": "B", "language": "sk"}, latest, token_b, log, synth.gpu_turn, b_results))
    b.start()
    a.join(5.0)
    assert not a.is_alive() and all(r["voice"] != "natural" for r in a_results)
    held.release()
    b.join(5.0)
    builds = [c for c, t in log if t == "<build>" and c[0] == "natural"]
    assert builds == [("natural", "B")]
