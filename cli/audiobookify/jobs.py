"""Several books converting at once, and the state the app shows for each.

Up to `MAX_CONCURRENT` Quick books and one Natural (GPU) book run at a time;
the rest wait their turn in their own line. A waiting
book reports itself as waiting, with its place in the line — never as
converting. Showing a queued book as "converting" is a lie the reader notices
within seconds, because its progress bar never moves.

Every change to a job emits the job's *whole* state rather than a delta, so the
app never has to reconstruct anything from a stream of partial updates; it just
replaces what it holds by id.
"""

from __future__ import annotations

import itertools
import queue
import threading
from dataclasses import dataclass, field
from typing import Callable

from .voicechoice import OMNIVOICE, engine_for

#: How many books convert at once. The rest wait in the queue.
#:
#: Two, because two is measurably the fastest. On this ten-core machine, with
#: every voice warmed, throughput is 0.35 books/s at one worker, **0.52 at
#: two**, and 0.40 at three: past two, onnxruntime's own threads contend and
#: both the total and the time to finish any single book get worse. Two also
#: holds two copies of the voice rather than three, about 800 MB instead of
#: 1.2 GB.
#:
#: Raising this does not convert a stack of books sooner -- it converts them
#: later, and uses more memory doing it. Re-measure before changing it.
MAX_CONCURRENT = 2

#: Natural (OmniVoice) books fill the GPU, so they get one worker of their own
#: and a waiting one never sits on a Quick book's worker.
CPU_LANE, GPU_LANE = "cpu", "gpu"


def lane_for(voice: str | None, language: str | None) -> str:
    """Which line a book waits in. Without a language yet, English is assumed;
    a Slovak Natural book found on opening still takes the GPU turn in turn."""
    return GPU_LANE if engine_for(voice or "", language or "") == OMNIVOICE else CPU_LANE

QUEUED = "queued"
READING = "reading"
CONVERTING = "converting"
SAVING = "saving"
DONE = "done"
FAILED = "failed"
CANCELLED = "cancelled"

#: States in which a job is finished and will never change again.
SETTLED = (DONE, FAILED, CANCELLED)


@dataclass
class Job:
    id: str
    source: str
    output_dir: str
    speed: str = "normal"
    single_file: bool = False
    language: str | None = None
    chapters: list[int] | None = None
    allow_download: bool = True
    voice: str = "natural"
    natural_steps: int = 16
    lane: str = CPU_LANE
    #: The finished book's manifest id, when the request named one.
    book_id: str | None = None

    state: str = QUEUED
    title: str = ""
    author: str = ""
    chapter_count: int = 0
    scanned: bool = False
    fraction: float = 0.0
    seconds_remaining: float | None = None
    message: str = "Waiting to start"
    outputs: list[str] = field(default_factory=list)
    audio_seconds: float = 0.0
    error: dict | None = None
    #: 1 for the next book in line, 2 for the one after it. 0 once a worker has
    #: picked the job up, or once it has finished.
    queue_position: int = 0

    @property
    def is_settled(self) -> bool:
        return self.state in SETTLED

    @property
    def display_name(self) -> str:
        """Something to show before the book has even been opened."""
        from pathlib import Path
        return self.title or Path(self.source).stem

    def as_dict(self) -> dict:
        return {
            "id": self.id,
            "state": self.state,
            "title": self.display_name,
            "author": self.author,
            "chapter_count": self.chapter_count,
            "scanned": self.scanned,
            "fraction": round(self.fraction, 4),
            "seconds_remaining": (round(self.seconds_remaining, 1)
                                  if self.seconds_remaining is not None else None),
            "message": self.message,
            "outputs": list(self.outputs),
            "audio_seconds": round(self.audio_seconds, 2),
            "single_file": self.single_file,
            "voice": self.voice,
            "error": self.error,
            "queue_position": self.queue_position,
            "lane": self.lane,
        }


class JobBoard:
    """Everything currently known about every conversion.

    Deliberately the only place job state is written. Two worker threads and
    the request reader all touch it, and scattering that would be the easiest
    way to produce a progress bar that disagrees with itself.
    """

    def __init__(self, on_change: Callable[[Job], None]) -> None:
        self._jobs: dict[str, Job] = {}
        self._order: list[str] = []
        self._cancels: dict[str, threading.Event] = {}
        self._lock = threading.Lock()
        self._ids = itertools.count(1)
        self._on_change = on_change

    def add(self, job_id: str | None = None, **fields) -> Job:
        with self._lock:
            # The Mac sends a phone's book under the phone's id; asked twice, it is one book.
            if job_id and job_id in self._jobs:
                return self._jobs[job_id]
            job = Job(id=job_id or f"job-{next(self._ids)}", **fields)
            self._jobs[job.id] = job
            self._order.append(job.id)
            self._cancels[job.id] = threading.Event()
            moved = self._renumber()
        self._announce(job, moved)
        return job

    def update(self, job_id: str, **fields) -> Job | None:
        """Change a job and announce it. Settled jobs never change again."""
        with self._lock:
            job = self._jobs.get(job_id)
            # Once a job is done, failed or stopped it is final. A worker that
            # finishes a chunk just after the reader hit Stop must not drag it
            # back to "converting".
            if job is None or job.is_settled:
                return job
            for key, value in fields.items():
                setattr(job, key, value)
            moved = self._renumber()
        self._announce(job, moved)
        return job

    def _renumber(self) -> list[Job]:
        """Re-number the waiting books and return the ones that moved.

        Called with the lock held. A book moving from third to second in the
        line has changed as far as the reader is concerned, and the app only
        learns about a job when it is announced -- so the movers have to be
        announced too, not just the job that triggered the change.
        """
        moved: list[Job] = []
        positions: dict[str, int] = {}
        for job_id in self._order:
            job = self._jobs.get(job_id)
            if job is None:
                continue
            wanted = 0
            if job.state == QUEUED:
                positions[job.lane] = wanted = positions.get(job.lane, 0) + 1
            if job.queue_position != wanted:
                job.queue_position = wanted
                moved.append(job)
        return moved

    def _announce(self, job: Job, moved: list[Job]) -> None:
        self._on_change(job)
        for other in moved:
            if other.id != job.id:
                self._on_change(other)

    def get(self, job_id: str) -> Job | None:
        with self._lock:
            return self._jobs.get(job_id)

    def all(self) -> list[Job]:
        with self._lock:
            return [self._jobs[i] for i in self._order if i in self._jobs]

    def active(self) -> list[Job]:
        return [job for job in self.all() if not job.is_settled]

    # -- cancellation ----------------------------------------------------

    def cancel(self, job_id: str | None) -> None:
        """Stop one job, or every unfinished job when given nothing."""
        with self._lock:
            targets = ([job_id] if job_id else
                       [i for i, j in self._jobs.items() if not j.is_settled])
            events = [self._cancels[i] for i in targets if i in self._cancels]
        for event in events:
            event.set()

    def is_cancelled(self, job_id: str) -> bool:
        with self._lock:
            event = self._cancels.get(job_id)
        return event.is_set() if event else False

    def forget_settled(self) -> None:
        """Drop finished jobs, so the list does not grow without end."""
        with self._lock:
            keep = [i for i in self._order
                    if i in self._jobs and not self._jobs[i].is_settled]
            self._jobs = {i: self._jobs[i] for i in keep}
            self._order = keep
            self._cancels = {i: self._cancels[i] for i in keep if i in self._cancels}


class JobRunner:
    """A small pool of workers per lane, each lane pulling off its own queue."""

    def __init__(self, board: JobBoard, convert: Callable[[Job], None],
                 workers: int = MAX_CONCURRENT, gpu_workers: int = 1) -> None:
        self._board = board
        self._convert = convert
        self._queues: dict[str, queue.Queue[str | None]] = {
            CPU_LANE: queue.Queue(), GPU_LANE: queue.Queue()}
        counts = {CPU_LANE: max(1, workers), GPU_LANE: max(1, gpu_workers)}
        self._workers = [
            (lane, threading.Thread(target=self._work, args=(self._queues[lane],),
                                    daemon=True, name=f"convert-{lane}-{n}"))
            for lane, count in counts.items() for n in range(count)
        ]
        for _lane, worker in self._workers:
            worker.start()

    def submit(self, job: Job) -> None:
        self._queues.get(job.lane, self._queues[CPU_LANE]).put(job.id)

    def stop(self) -> None:
        for lane, _worker in self._workers:
            self._queues[lane].put(None)

    def _work(self, jobs: "queue.Queue[str | None]") -> None:
        while True:
            job_id = jobs.get()
            if job_id is None:
                return
            job = self._board.get(job_id)
            if job is None or job.is_settled:
                continue
            # A job cancelled while still queued never starts at all.
            if self._board.is_cancelled(job_id):
                self._board.update(job_id, state=CANCELLED, message="Stopped")
                continue
            self._convert(job)
