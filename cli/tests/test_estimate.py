import pytest

from audiobookify.estimate import Progress, humanise


def test_fraction_is_characters_done_over_total():
    assert Progress(250, 1000, 10.0).fraction == 0.25


def test_fraction_never_exceeds_one_or_drops_below_zero():
    assert Progress(1500, 1000, 10.0).fraction == 1.0
    assert Progress(-5, 1000, 10.0).fraction == 0.0


def test_fraction_is_zero_when_there_is_nothing_to_do():
    assert Progress(0, 0, 1.0).fraction == 0.0


def test_estimate_is_withheld_until_enough_work_has_happened():
    """A guess from the first 1% is dominated by warm-up and will be wrong."""
    assert Progress(5, 10_000, 5.0).seconds_remaining is None


def test_estimate_is_withheld_in_the_first_moments():
    assert Progress(500, 1000, 0.2).seconds_remaining is None


def test_estimate_extrapolates_from_the_measured_rate():
    # 400 of 1000 characters in 4s -> 100 chars/s -> 600 left -> 6s.
    assert Progress(400, 1000, 4.0).seconds_remaining == pytest.approx(6.0)


def test_estimate_reaches_zero_at_the_end():
    assert Progress(1000, 1000, 10.0).seconds_remaining == pytest.approx(0.0)


def test_estimate_is_none_before_anything_is_done():
    assert Progress(0, 1000, 5.0).seconds_remaining is None


def test_a_faster_run_predicts_less_time_left():
    slow = Progress(400, 1000, 8.0).seconds_remaining
    fast = Progress(400, 1000, 4.0).seconds_remaining
    assert fast < slow


@pytest.mark.parametrize("seconds,expected", [
    (None, "Working out how long this will take"),
    (5, "Less than a minute left"),
    (44, "Less than a minute left"),
    (60, "About a minute left"),
    (150, "About 3 minutes left"),
    (1800, "About 30 minutes left"),
    (3600, "About an hour left"),
    (5400, "About an hour and 30 minutes left"),
    (9000, "About 2 hours and 30 minutes left"),
    (7200, "About 2 hours left"),
])
def test_durations_are_phrased_for_a_person(seconds, expected):
    assert humanise(seconds) == expected


def test_no_false_precision_creeps_in():
    """Never show seconds beyond the first minute; the number is a guess."""
    assert "second" not in humanise(600)
    assert ":" not in humanise(600)


@pytest.mark.parametrize("seconds,expected_minutes", [
    (150, 3),   # 2.5 -> 3, not Python's default round-half-to-even 2
    (210, 4),   # 3.5 -> 4
    (269, 4),
])
def test_half_minutes_round_up_rather_than_to_even(seconds, expected_minutes):
    assert humanise(seconds) == f"About {expected_minutes} minutes left"


# --- concat list paths -------------------------------------------------------

def test_m4b_concat_list_uses_absolute_paths(tmp_path, monkeypatch):
    """ffmpeg resolves relative concat entries against the list file's own
    directory (a temp dir), not the working directory, so a relative chapter
    path silently becomes unopenable."""
    import os
    from audiobookify.audio import ChapterAudio, build_m4b

    monkeypatch.chdir(tmp_path)
    (tmp_path / "chapters").mkdir()
    relative = os.path.join("chapters", "001.wav")

    written: dict[str, str] = {}

    def capture(args):
        for index, value in enumerate(args):
            if value == "-i" and args[index + 1].endswith("chapters.txt"):
                written["list"] = open(args[index + 1], encoding="utf-8").read()
        raise RuntimeError("stop before invoking ffmpeg")

    monkeypatch.setattr("audiobookify.audio._run", capture)
    try:
        build_m4b([ChapterAudio(title="One", wav_path=relative, duration_seconds=1.0)],
                  str(tmp_path / "out.m4b"), book_title="B", author="A",
                  cover=None, cover_mime=None, sample_rate=22050)
    except RuntimeError:
        pass

    assert "list" in written, "concat list was never written"
    for line in written["list"].splitlines():
        path = line[len("file '"):-1]
        assert os.path.isabs(path), f"relative path in concat list: {path}"
