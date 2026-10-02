import threading
import time

from audiobookify.jobs import (CANCELLED, CONVERTING, DONE, FAILED, QUEUED,
                               Job, JobBoard, JobRunner)


def board_with_log():
    seen = []
    board = JobBoard(on_change=lambda job: seen.append((job.id, job.state)))
    return board, seen


def add(board, **overrides):
    fields = {"source": "/books/kniha.epub", "output_dir": "/out"}
    fields.update(overrides)
    return board.add(**fields)


# --- identity and listing -----------------------------------------------------

def test_every_job_gets_its_own_id():
    board, _ = board_with_log()
    assert add(board).id != add(board).id


def test_jobs_keep_the_order_they_were_added():
    board, _ = board_with_log()
    ids = [add(board, source=f"/b/{n}.epub").id for n in range(3)]
    assert [job.id for job in board.all()] == ids


def test_a_new_job_is_queued_and_says_so():
    board, _ = board_with_log()
    job = add(board)
    assert job.state == QUEUED
    assert job.message


def test_a_job_shows_the_filename_until_the_book_is_opened():
    board, _ = board_with_log()
    job = add(board, source="/books/Moja Kniha.epub")
    assert job.display_name == "Moja Kniha"
    board.update(job.id, title="Skutočný názov")
    assert board.get(job.id).display_name == "Skutočný názov"


def test_active_excludes_finished_work():
    board, _ = board_with_log()
    first, second = add(board), add(board)
    board.update(first.id, state=DONE)
    assert [job.id for job in board.active()] == [second.id]


def test_forgetting_settled_jobs_keeps_the_running_ones():
    board, _ = board_with_log()
    done, running = add(board), add(board)
    board.update(done.id, state=DONE)
    board.forget_settled()
    assert [job.id for job in board.all()] == [running.id]


# --- announcing changes -------------------------------------------------------

def test_adding_a_job_announces_it():
    board, seen = board_with_log()
    job = add(board)
    assert seen == [(job.id, QUEUED)]


def test_every_change_is_announced():
    board, seen = board_with_log()
    job = add(board)
    board.update(job.id, state=CONVERTING, fraction=0.5)
    assert seen[-1] == (job.id, CONVERTING)


def test_the_whole_state_travels_not_a_delta():
    """The app replaces what it holds by id, so a partial update would lose
    whatever it did not mention."""
    board, _ = board_with_log()
    job = add(board)
    board.update(job.id, state=CONVERTING, title="Kniha", fraction=0.25)
    payload = board.get(job.id).as_dict()
    assert payload["id"] and payload["title"] == "Kniha"
    assert payload["state"] == CONVERTING and payload["fraction"] == 0.25
    assert "message" in payload and "outputs" in payload


def test_a_finished_job_never_changes_again():
    """A worker finishing a chunk just after Stop must not revive the job."""
    board, _ = board_with_log()
    job = add(board)
    board.update(job.id, state=CANCELLED)
    board.update(job.id, state=CONVERTING, fraction=0.9)
    assert board.get(job.id).state == CANCELLED
    assert board.get(job.id).fraction == 0.0


def test_updating_a_job_that_does_not_exist_is_harmless():
    board, _ = board_with_log()
    assert board.update("job-999", state=DONE) is None


# --- cancelling ---------------------------------------------------------------

def test_cancelling_one_job_leaves_the_others_alone():
    board, _ = board_with_log()
    first, second = add(board), add(board)
    board.cancel(first.id)
    assert board.is_cancelled(first.id)
    assert not board.is_cancelled(second.id)


def test_cancelling_everything_stops_every_unfinished_job():
    board, _ = board_with_log()
    first, second, third = add(board), add(board), add(board)
    board.update(third.id, state=DONE)
    board.cancel(None)
    assert board.is_cancelled(first.id) and board.is_cancelled(second.id)


# --- the worker pool ----------------------------------------------------------

def test_jobs_actually_run():
    board, _ = board_with_log()
    finished = threading.Event()

    def convert(job):
        board.update(job.id, state=DONE)
        finished.set()

    runner = JobRunner(board, convert, workers=1)
    runner.submit(add(board))
    assert finished.wait(5)
    runner.stop()


def test_two_jobs_run_at_the_same_time():
    """The whole point of the feature: the second must not wait for the first."""
    board, _ = board_with_log()
    both_inside = threading.Barrier(2, timeout=5)

    def convert(job):
        both_inside.wait()          # only passes if two are running together
        board.update(job.id, state=DONE)

    runner = JobRunner(board, convert, workers=2)
    for _ in range(2):
        runner.submit(add(board))

    deadline = time.monotonic() + 5
    while time.monotonic() < deadline and len(board.active()) > 0:
        time.sleep(0.02)
    assert board.active() == []
    runner.stop()


def test_a_third_job_waits_for_a_free_worker():
    board, _ = board_with_log()
    started = threading.Semaphore(0)
    release = threading.Event()

    def convert(job):
        started.release()
        release.wait(5)
        board.update(job.id, state=DONE)

    runner = JobRunner(board, convert, workers=2)
    jobs = [add(board) for _ in range(3)]
    for job in jobs:
        runner.submit(job)

    assert started.acquire(timeout=5) and started.acquire(timeout=5)
    # With both workers held, the third cannot have started.
    assert not started.acquire(timeout=0.4)
    assert board.get(jobs[2].id).state == QUEUED

    release.set()
    assert started.acquire(timeout=5)
    runner.stop()


def test_a_job_cancelled_while_queued_never_starts():
    board, _ = board_with_log()
    ran = []
    release = threading.Event()

    def convert(job):
        ran.append(job.id)
        release.wait(5)

    runner = JobRunner(board, convert, workers=1)
    blocker, victim = add(board), add(board)
    runner.submit(blocker)
    runner.submit(victim)

    time.sleep(0.2)
    board.cancel(victim.id)
    release.set()

    deadline = time.monotonic() + 5
    while time.monotonic() < deadline and board.get(victim.id).state == QUEUED:
        time.sleep(0.02)

    assert victim.id not in ran, "a cancelled job should never be converted"
    assert board.get(victim.id).state == CANCELLED
    runner.stop()


# --- waiting is not converting ------------------------------------------------
# A book sitting in the queue must say so. Showing it as "converting" when no
# worker has touched it is a lie the reader will notice: the bar never moves.

def test_a_queued_job_is_not_pretending_to_convert():
    board, _ = board_with_log()
    job = add(board)
    assert job.state == QUEUED
    assert job.as_dict()["state"] == QUEUED
    assert job.as_dict()["fraction"] == 0.0


def test_waiting_jobs_are_numbered_in_line():
    board, _ = board_with_log()
    first, second, third = add(board), add(board), add(board)
    assert board.get(first.id).queue_position == 1
    assert board.get(second.id).queue_position == 2
    assert board.get(third.id).queue_position == 3


def test_a_job_that_starts_converting_leaves_the_line():
    board, _ = board_with_log()
    first, second = add(board), add(board)
    board.update(first.id, state=CONVERTING)
    assert board.get(first.id).queue_position == 0
    assert board.get(second.id).queue_position == 1, "the rest should move up"


def test_the_line_closes_up_when_a_job_is_cancelled():
    board, _ = board_with_log()
    first, second, third = add(board), add(board), add(board)
    board.update(second.id, state=CANCELLED)
    assert board.get(first.id).queue_position == 1
    assert board.get(third.id).queue_position == 2


def test_everyone_whose_place_changed_is_announced():
    """The app is told about a job only when it is announced, so a book that
    moves from third to second in the queue has to be announced too."""
    board, seen = board_with_log()
    first, second, third = add(board), add(board), add(board)
    seen.clear()

    board.update(first.id, state=CONVERTING)

    announced = {job_id for job_id, _state in seen}
    assert first.id in announced, "the job that started must be announced"
    assert second.id in announced and third.id in announced, \
        "the books that moved up the queue must be announced too"


def test_nothing_is_announced_when_no_place_changed():
    board, seen = board_with_log()
    job = add(board)
    seen.clear()
    board.update(job.id, fraction=0.5)
    assert seen == [(job.id, QUEUED)], "only the job that actually changed"


def test_a_finished_job_has_no_place_in_the_line():
    board, _ = board_with_log()
    job = add(board)
    board.update(job.id, state=DONE)
    assert board.get(job.id).queue_position == 0


def test_the_queue_position_travels_to_the_app():
    board, _ = board_with_log()
    add(board)
    second = add(board)
    assert board.get(second.id).as_dict()["queue_position"] == 2


# --- Natural books on the GPU have a line of their own -------------------------

def _sidecar_holding_every_book(monkeypatch):
    import io

    from audiobookify.sidecar import Sidecar

    release, started = threading.Event(), []

    def hold(self, job):
        started.append(job.voice)
        self._board.update(job.id, state=CONVERTING)
        release.wait(5)
        self._board.update(job.id, state=DONE)

    monkeypatch.setattr(Sidecar, "_run_job", hold)
    return Sidecar(out=io.StringIO()), release, started


def _queue(sidecar, voice, count):
    for n in range(count):
        sidecar._convert({"input": f"/b/{voice}-{n}.md", "language": "sk", "voice": voice})


def _wait_for(condition, timeout=2.0):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline and not condition():
        time.sleep(0.02)
    return condition()


def test_two_natural_books_never_hold_up_a_quick_one(monkeypatch):
    sidecar, release, started = _sidecar_holding_every_book(monkeypatch)
    try:
        _queue(sidecar, "natural", 2)
        _queue(sidecar, "quick", 1)
        assert _wait_for(lambda: "quick" in started), "the Quick book waited behind Natural ones"
        assert started.count("natural") == 1, "Natural books are made one at a time"
    finally:
        release.set()


def test_each_line_numbers_its_own_waiting_books(monkeypatch):
    sidecar, release, started = _sidecar_holding_every_book(monkeypatch)
    try:
        _queue(sidecar, "natural", 3)
        _queue(sidecar, "quick", 3)
        assert _wait_for(lambda: len(started) == 3)
        waiting = {(job.voice, job.queue_position) for job in sidecar._board.all()
                   if job.state == QUEUED}
        assert waiting == {("natural", 1), ("natural", 2), ("quick", 1)}
    finally:
        release.set()


def test_the_app_is_told_which_line_a_book_waits_in():
    board, _ = board_with_log()
    assert add(board, lane="gpu").as_dict()["lane"] == "gpu"
    assert add(board).as_dict()["lane"] == "cpu"


def test_a_job_can_carry_the_id_it_was_asked_for():
    board, _ = board_with_log()
    assert add(board, job_id="abc123").id == "abc123"


def test_asking_twice_for_one_id_adds_one_job():
    board, _ = board_with_log()
    first = add(board, job_id="abc123")
    assert add(board, job_id="abc123") is first
    assert len(board.all()) == 1
