"""The sidecar is driven as a real subprocess, exactly as the Mac app drives it.

Mocking the process boundary would test everything except the thing most likely
to break: line buffering, flushing, and staying alive after an error.
"""

import json
import select
import subprocess
import sys
import time
from pathlib import Path

import pytest

REPO = Path(__file__).resolve().parents[1]
TIMEOUT = 60


class SidecarProcess:
    """Talks to the sidecar over stdin/stdout, one JSON line at a time."""

    def __init__(self, voice_dir: Path, extra_env: dict | None = None):
        self.process = subprocess.Popen(
            [sys.executable, "-m", "audiobookify.sidecar"],
            cwd=REPO, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            # Discarded, not piped. A pipe nobody reads fills its 64 KB buffer
            # and the sidecar then blocks forever writing to it -- which hung
            # the whole suite the moment a test ran a real conversion, because
            # only a conversion is chatty enough to fill it.
            stderr=subprocess.DEVNULL, text=True, bufsize=1,
            env={"PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin",
                 "AUDIOBOOKIFY_VOICE_DIR": str(voice_dir),
                 "HOME": str(Path.home()), **(extra_env or {})},
        )

    def send(self, **request):
        self.process.stdin.write(json.dumps(request) + "\n")
        self.process.stdin.flush()

    def read_event(self, timeout=TIMEOUT):
        """Read one event, or fail.

        `readline()` alone blocks forever, so a deadline around it is a lie:
        when the sidecar emitted an error instead of the awaited event, the
        suite hung for minutes rather than failing in a second. `select` makes
        the timeout real.
        """
        deadline = time.monotonic() + timeout
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise AssertionError(f"timed out after {timeout}s waiting for an event")
            if not select.select([self.process.stdout], [], [], remaining)[0]:
                continue
            line = self.process.stdout.readline()
            if not line:
                raise AssertionError("sidecar closed its output unexpectedly")
            line = line.strip()
            if line:
                return json.loads(line)

    def wait_for_job(self, states=("done", "failed", "cancelled"), timeout=TIMEOUT):
        """Wait for a job to settle, and hand back its final state.

        Conversions are jobs now: they report a stream of `job` events carrying
        the whole state each time, rather than a fixed parsed/progress/done
        sequence.
        """
        deadline = time.monotonic() + timeout
        seen = []
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise AssertionError(
                    f"no job settled in {timeout}s; last seen {seen[-3:]}")
            payload = self.read_event(timeout=remaining)
            if payload["event"] != "job":
                continue
            seen.append((payload["id"], payload["state"]))
            if payload["state"] in states:
                return payload

    def read_until(self, event, timeout=TIMEOUT):
        seen = []
        deadline = time.monotonic() + timeout
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise AssertionError(
                    f"never saw {event!r}; got {[s['event'] for s in seen]}")
            payload = self.read_event(timeout=remaining)
            seen.append(payload)
            if payload["event"] == event:
                return payload, seen
            # An error means the awaited event is never coming. Say so now,
            # with the reason, instead of waiting out the clock.
            if payload["event"] == "error" and event != "error":
                raise AssertionError(
                    f"waiting for {event!r} but the converter reported an error: "
                    f"{payload.get('message')} | {str(payload.get('detail', ''))[:300]}")

    def close(self):
        try:
            self.send(command="quit")
            self.process.wait(timeout=10)
        except Exception:
            self.process.kill()


@pytest.fixture
def sidecar(tmp_path):
    process = SidecarProcess(tmp_path / "voices")
    assert process.read_event()["event"] == "ready"
    yield process
    process.close()


REAL_VOICES = Path.home() / "Library" / "Application Support" / "Audiobookify" / "voices"


@pytest.fixture
def sidecar_with_voices():
    """A sidecar pointed at the real installed voices.

    The plain `sidecar` fixture uses an empty temp directory on purpose, so
    tests cannot accidentally reach the network. A test that actually converts
    needs the installed voice instead -- pointing it at the temp directory made
    it download 63 MB and hang the suite.
    """
    if not (REAL_VOICES / "sk_SK-lili-medium.onnx").is_file():
        pytest.skip("Slovak voice not installed; run `voices --download sk`")
    process = SidecarProcess(REAL_VOICES)
    assert process.read_event()["event"] == "ready"
    yield process
    process.close()


# --- protocol ---------------------------------------------------------------

def test_it_announces_itself_with_a_protocol_version(tmp_path):
    process = SidecarProcess(tmp_path / "voices")
    try:
        first = process.read_event()
        assert first == {"event": "ready", "protocol": 1}
    finally:
        process.close()


def test_every_line_of_output_is_standalone_json(sidecar):
    sidecar.send(command="status")
    payload = sidecar.read_event()
    assert isinstance(payload, dict) and "event" in payload


def test_status_reports_which_languages_are_ready(sidecar):
    sidecar.send(command="status")
    payload = sidecar.read_event()
    assert payload["event"] == "status"
    assert set(payload["ready"]) == {"sk", "en"}
    assert payload["ready"] == {"sk": False, "en": False}  # empty voice dir


def test_a_malformed_line_does_not_kill_the_process(sidecar):
    sidecar.process.stdin.write("this is not json\n")
    sidecar.process.stdin.flush()
    assert sidecar.read_event()["event"] == "error"

    # Still alive and serving.
    sidecar.send(command="status")
    assert sidecar.read_event()["event"] == "status"


def test_a_json_array_is_rejected_as_a_request(sidecar):
    sidecar.process.stdin.write("[1, 2, 3]\n")
    sidecar.process.stdin.flush()
    assert sidecar.read_event()["event"] == "error"
    sidecar.send(command="status")
    assert sidecar.read_event()["event"] == "status"


def test_an_unknown_command_is_an_error_not_a_crash(sidecar):
    sidecar.send(command="please_explode")
    assert sidecar.read_event()["event"] == "error"
    sidecar.send(command="status")
    assert sidecar.read_event()["event"] == "status"


def test_blank_lines_are_ignored(sidecar):
    sidecar.process.stdin.write("\n\n\n")
    sidecar.process.stdin.flush()
    sidecar.send(command="status")
    assert sidecar.read_event()["event"] == "status"


# --- errors are in plain language ------------------------------------------

def test_an_unsupported_file_is_explained_in_plain_language(sidecar, tmp_path):
    bad = tmp_path / "notes.txt"
    bad.write_text("hello")
    sidecar.send(command="inspect", input=str(bad))

    payload = sidecar.read_event()
    assert payload["event"] == "error"
    assert payload["message"] and payload["suggestion"]
    assert not any(token in json.dumps(payload).lower()
                   for token in ("traceback", "exception", "piper", "onnx"))


def test_a_corrupt_book_is_explained_in_plain_language(sidecar, tmp_path):
    broken = tmp_path / "book.epub"
    broken.write_bytes(b"definitely not a zip file")
    sidecar.send(command="inspect", input=str(broken))

    _stage_or_error = sidecar.read_event()
    payload = (_stage_or_error if _stage_or_error["event"] == "error"
               else sidecar.read_event())
    assert payload["event"] == "error"
    assert "damaged" in payload["message"].lower()


def test_a_missing_voice_while_offline_is_explained_not_crashed(sidecar):
    epub = REPO.parent / "samples" / "slovak.epub"
    if not epub.exists():
        pytest.skip("slovak fixture not generated")

    sidecar.send(command="convert", input=str(epub),
                 output_dir=str(REPO / "out" / "should-not-appear"),
                 allow_download=False, voice="quick")
    job = sidecar.wait_for_job()
    assert job["state"] == "failed"
    assert "voice" in job["error"]["message"].lower()
    assert job["error"]["suggestion"]


def test_the_process_survives_an_error_and_serves_the_next_request(sidecar, tmp_path):
    bad = tmp_path / "x.txt"
    bad.write_text("x")
    for _ in range(3):
        sidecar.send(command="inspect", input=str(bad))
        assert sidecar.read_event()["event"] == "error"
    sidecar.send(command="status")
    assert sidecar.read_event()["event"] == "status"


# --- inspecting a real book -------------------------------------------------

def test_inspect_reports_the_book_without_synthesising(sidecar):
    epub = REPO.parent / "samples" / "slovak.epub"
    if not epub.exists():
        pytest.skip("slovak fixture not generated")

    sidecar.send(command="inspect", input=str(epub))
    payload, seen = sidecar.read_until("parsed")

    assert payload["language"] == "sk"
    assert payload["chapters"] == 2
    assert payload["title"]
    assert payload["characters"] > 0
    assert not payload["scanned"]
    # Nothing was synthesised, so no progress should have been reported.
    assert not any(item["event"] == "progress" for item in seen)


def test_inspect_answers_with_exactly_one_event(sidecar):
    """Inspecting is a question, not a job: one `parsed` reply and nothing else.
    Progress belongs to conversions, which are reported as jobs."""
    epub = REPO.parent / "samples" / "slovak.epub"
    if not epub.exists():
        pytest.skip("slovak fixture not generated")

    sidecar.send(command="inspect", input=str(epub))
    payload, seen = sidecar.read_until("parsed")
    assert payload["title"]
    assert [item["event"] for item in seen] == ["parsed"]


# --- the library ------------------------------------------------------------

def test_library_is_empty_before_anything_is_converted(sidecar, tmp_path):
    sidecar.send(command="library", directory=str(tmp_path / "empty-library"))
    payload = sidecar.read_event()
    assert payload["event"] == "library"
    assert payload["books"] == []


def test_a_converted_book_appears_in_the_library(sidecar_with_voices, tmp_path):
    epub = REPO.parent / "samples" / "slovak.epub"
    if not epub.exists():
        pytest.skip("slovak fixture not generated")
    sidecar = sidecar_with_voices

    library = tmp_path / "library"
    sidecar.send(command="convert", input=str(epub), output_dir=str(library),
                 voice="quick", speed="normal", single_file=False)
    done = sidecar.wait_for_job(timeout=300)
    assert done["state"] == "done", done.get("error")

    folder = Path(done["outputs"][0])
    assert folder.is_dir(), "the first output should be the book's own folder"
    assert (folder / "audiobook.json").is_file()
    assert sorted(p.name for p in folder.glob("*.mp3"))

    # Nothing loose beside it: one folder per book, and that is the whole library.
    assert [p.name for p in library.iterdir()] == [folder.name]

    sidecar.send(command="library", directory=str(library))
    payload, _ = sidecar.read_until("library")
    assert len(payload["books"]) == 1
    book = payload["books"][0]
    assert book["title"] == "Alicine dobrodružstvá v krajine zázrakov"
    assert book["chapter_count"] == 2
    assert book["total_seconds"] > 0
    assert book["kind"] == "chapters"


def test_a_book_asked_for_by_id_is_made_under_that_id(sidecar_with_voices, tmp_path):
    epub = REPO.parent / "samples" / "slovak.epub"
    if not epub.exists():
        pytest.skip("slovak fixture not generated")
    library = tmp_path / "library"
    sidecar_with_voices.send(command="convert", input=str(epub), output_dir=str(library),
                             speed="normal", single_file=True, id="abc123")
    done = sidecar_with_voices.wait_for_job(timeout=300)
    assert done["state"] == "done", done.get("error")
    assert done["id"] == "abc123"
    manifest = json.loads((Path(done["outputs"][0]) / "audiobook.json").read_text(encoding="utf-8"))
    assert manifest["id"] == "abc123"


def test_a_second_conversion_does_not_overwrite_the_first(sidecar, tmp_path):
    library = tmp_path / "library"
    first = library / "Kniha"
    first.mkdir(parents=True)
    (first / "01 One.mp3").write_bytes(b"audio")

    from audiobookify.sidecar import _unique_folder
    assert _unique_folder(library, "Kniha").name == "Kniha (2)"


def test_packaging_a_chapter_folder_produces_one_shareable_file(sidecar, tmp_path):
    folder = tmp_path / "Kniha"
    folder.mkdir()
    for name in ("01 One.mp3", "02 Two.mp3"):
        (folder / name).write_bytes(b"audio" * 50)

    sidecar.send(command="package", folder=str(folder))
    payload, _ = sidecar.read_until("packaged")
    zipped = Path(payload["path"])
    assert zipped.is_file() and zipped.suffix == ".zip"

    import zipfile
    with zipfile.ZipFile(zipped) as archive:
        assert sorted(archive.namelist()) == ["01 One.mp3", "02 Two.mp3"]


def test_a_single_file_audiobook_can_be_shared(sidecar, tmp_path):
    """The bug this covers: `.m4b` was missing from the packaging suffix list,
    so every joined audiobook answered the share button with an error about
    choosing a different kind of *input* file -- and the app, showing the
    library, had nowhere to display it. The button looked dead."""
    folder = tmp_path / "Kniha"
    folder.mkdir()
    (folder / "Kniha.m4b").write_bytes(b"audio" * 50)

    sidecar.send(command="package", folder=str(folder))
    payload, _ = sidecar.read_until("packaged")
    assert Path(payload["path"]).is_file()


def test_a_single_file_audiobook_is_shared_as_itself_not_as_a_zip(sidecar, tmp_path):
    """One joined file is already one shareable thing. Wrapping it in a zip
    doubles the disk and the wait, and arrives as something to unpack."""
    folder = tmp_path / "Kniha"
    folder.mkdir()
    (folder / "Kniha.m4b").write_bytes(b"audio" * 50)

    sidecar.send(command="package", folder=str(folder))
    payload, _ = sidecar.read_until("packaged")
    assert Path(payload["path"]) == folder / "Kniha.m4b"


def test_packaging_a_folder_with_no_audio_is_a_plain_language_error(sidecar, tmp_path):
    empty = tmp_path / "nothing"
    empty.mkdir()
    sidecar.send(command="package", folder=str(empty))
    payload, _ = sidecar.read_until("error")
    assert payload["message"] and payload["suggestion"]


# --- choosing chapters -------------------------------------------------------

def test_inspect_lists_every_chapter_so_they_can_be_ticked(sidecar):
    epub = REPO.parent / "samples" / "slovak.epub"
    if not epub.exists():
        pytest.skip("slovak fixture not generated")

    sidecar.send(command="inspect", input=str(epub))
    payload, _ = sidecar.read_until("parsed")

    listing = payload["chapter_list"]
    assert len(listing) == payload["chapters"] == 2
    assert [c["index"] for c in listing] == [0, 1]
    assert [c["title"] for c in listing] == ["Prvá kapitola", "Druhá kapitola"]
    for chapter in listing:
        assert chapter["characters"] > 0
        assert chapter["estimated_seconds"] > 0


def test_only_the_chosen_chapters_are_converted(sidecar_with_voices, tmp_path):
    epub = REPO.parent / "samples" / "slovak.epub"
    if not epub.exists():
        pytest.skip("slovak fixture not generated")
    sidecar = sidecar_with_voices

    library = tmp_path / "library"
    sidecar.send(command="convert", input=str(epub), output_dir=str(library),
                 voice="quick", speed="normal", single_file=False, chapters=[1])
    done = sidecar.wait_for_job(timeout=300)
    assert done["state"] == "done", done.get("error")

    folder = Path(done["outputs"][0])
    mp3s = sorted(p.name for p in folder.glob("*.mp3"))
    assert len(mp3s) == 1, f"expected one chapter, got {mp3s}"
    assert "Druhá kapitola" in mp3s[0]


def test_chosen_chapters_can_be_joined_into_one_file(sidecar_with_voices, tmp_path):
    epub = REPO.parent / "samples" / "slovak.epub"
    if not epub.exists():
        pytest.skip("slovak fixture not generated")
    sidecar = sidecar_with_voices

    library = tmp_path / "library"
    sidecar.send(command="convert", input=str(epub), output_dir=str(library),
                 voice="quick", speed="normal", single_file=True, chapters=[0, 1])
    done = sidecar.wait_for_job(timeout=300)
    assert done["state"] == "done", done.get("error")

    folder = Path(done["outputs"][0])
    assert [p.name for p in folder.glob("*.m4b")]
    assert not list(folder.glob("*.mp3"))


def test_choosing_no_chapters_is_a_plain_language_error(sidecar_with_voices, tmp_path):
    epub = REPO.parent / "samples" / "slovak.epub"
    if not epub.exists():
        pytest.skip("slovak fixture not generated")
    sidecar = sidecar_with_voices

    sidecar.send(command="convert", input=str(epub),
                 output_dir=str(tmp_path / "library"), chapters=[],
                 voice="quick")
    job = sidecar.wait_for_job()
    assert job["state"] == "failed"
    assert "chapter" in job["error"]["message"].lower()
    assert job["error"]["suggestion"]


def test_books_beyond_the_worker_count_report_themselves_as_waiting(tmp_path):
    """The complaint this guards against: a book sitting in the queue showing
    as though it were already converting."""
    from audiobookify.jobs import MAX_CONCURRENT

    process = SidecarProcess(tmp_path / "voices")
    assert process.read_event()["event"] == "ready"
    try:
        # One more than can possibly run at once, so at least one must wait.
        for index in range(MAX_CONCURRENT + 2):
            missing = tmp_path / f"book-{index}.epub"
            missing.write_bytes(b"not really an epub")
            process.send(command="convert", input=str(missing),
                         output_dir=str(tmp_path / "out"))

        seen: dict[str, dict] = {}
        waiting_positions = set()
        deadline = time.monotonic() + 30
        while time.monotonic() < deadline:
            payload = process.read_event(timeout=10)
            if payload["event"] != "job":
                continue
            seen[payload["id"]] = payload
            if payload["state"] == "queued":
                waiting_positions.add(payload["queue_position"])
            if len(seen) >= MAX_CONCURRENT + 2 and all(
                    j["state"] in ("done", "failed", "cancelled") for j in seen.values()):
                break

        assert waiting_positions, "no book ever reported itself as waiting"
        assert 1 in waiting_positions, "the queue should number from one"
        assert max(waiting_positions) >= 2, "later books should be further back"
    finally:
        process.close()


def test_a_natural_book_without_its_download_offline_says_so_plainly(sidecar, tmp_path):
    book = tmp_path / "kniha.md"
    book.write_text("# Kapitola\n\nDobrý deň. Toto je veta.\n")
    sidecar.send(command="convert", input=str(book), output_dir=str(tmp_path / "out"),
                 language="sk", voice="natural", allow_download=False)
    job = sidecar.wait_for_job()
    assert job["state"] == "failed"
    assert job["voice"] == "natural"
    assert "download" in (job["error"]["message"] + job["error"]["suggestion"]).lower()


def _estimates(process, count):
    return {e["voice"]: e for e in (process.read_event() for _ in range(count))}


def test_estimate_without_installed_voices_is_a_guess_for_every_voice(sidecar, tmp_path):
    book = tmp_path / "kniha.md"
    book.write_text("# Kapitola\n\nDobrý deň. Toto je veta.\n" * 5)
    sidecar.send(command="estimate", input=str(book), language="sk")
    found = _estimates(sidecar, 2)
    assert set(found) == {"quick", "natural"}
    assert all(e["event"] == "estimate" and e["measured"] is False and e["work_seconds"] > 0
               for e in found.values())


def test_estimate_times_the_installed_quick_voice(sidecar_with_voices, tmp_path):
    book = tmp_path / "kniha.md"
    book.write_text("# Kapitola\n\nDobrý deň. Toto je veta.\n" * 5)
    sidecar_with_voices.send(command="estimate", input=str(book), language="sk",
                             voices=["quick"])
    event = sidecar_with_voices.read_event()
    assert event["event"] == "estimate" and event["voice"] == "quick"
    assert event["measured"] is True and event["work_seconds"] > 0


def test_estimate_events_echo_the_request_id(sidecar, tmp_path):
    book = tmp_path / "kniha.md"
    book.write_text("# Kapitola\n\nDobrý deň. Toto je veta.\n" * 5)
    sidecar.send(command="estimate", input=str(book), language="sk", id="req-7")
    assert [e["id"] for e in _estimates(sidecar, 2).values()] == ["req-7", "req-7"]


UNREACHABLE = {"HTTPS_PROXY": "http://127.0.0.1:9", "HTTP_PROXY": "http://127.0.0.1:9"}


@pytest.mark.parametrize("language", ["sk", "en"])
def test_a_first_natural_book_with_no_network_says_the_download_failed(tmp_path, language):
    process = SidecarProcess(tmp_path / "voices", extra_env=UNREACHABLE)
    assert process.read_event()["event"] == "ready"
    try:
        book = tmp_path / "kniha.md"
        book.write_text("# Kapitola\n\nDobrý deň. Toto je veta.\n")
        process.send(command="convert", input=str(book), output_dir=str(tmp_path / "out"),
                     language=language, voice="natural", allow_download=True)
        job = process.wait_for_job()
        assert job["state"] == "failed"
        assert "download" in (job["error"]["message"] + job["error"]["suggestion"]).lower()
        assert "unexpected" not in job["error"]["message"].lower()
    finally:
        process.close()


def test_status_tells_the_phone_the_macs_paces(sidecar):
    sidecar.send(command="status")
    payload, _ = sidecar.read_until("status")
    assert payload["paces"] == {}
