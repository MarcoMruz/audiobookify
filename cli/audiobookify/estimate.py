"""Turning "how far along are we" into "how long is left".

Kept separate from the sidecar so the arithmetic can be tested without spawning
a process or synthesising anything.
"""

from __future__ import annotations

from dataclasses import dataclass

#: Below this fraction the rate measured so far is dominated by warm-up and
#: makes for a wildly wrong estimate. Better to say nothing than to say "4
#: minutes" and then change to "20 seconds".
MIN_FRACTION_FOR_ESTIMATE = 0.04
#: ...and a floor in absolute terms too, for very short books where 4% is a
#: single chunk.
MIN_SECONDS_FOR_ESTIMATE = 1.5


@dataclass(frozen=True)
class Progress:
    characters_done: int
    characters_total: int
    elapsed_seconds: float

    @property
    def fraction(self) -> float:
        if self.characters_total <= 0:
            return 0.0
        return min(1.0, max(0.0, self.characters_done / self.characters_total))

    @property
    def seconds_remaining(self) -> float | None:
        """None until there is enough evidence to make an honest guess."""
        if self.characters_done <= 0 or self.characters_total <= 0:
            return None
        if self.elapsed_seconds < MIN_SECONDS_FOR_ESTIMATE:
            return None
        if self.fraction < MIN_FRACTION_FOR_ESTIMATE:
            return None

        rate = self.characters_done / self.elapsed_seconds
        if rate <= 0:
            return None
        return max(0.0, (self.characters_total - self.characters_done) / rate)


def humanise(seconds: float | None) -> str:
    """A duration a non-technical reader can act on.

    Deliberately coarse: false precision ("3 minutes 47 seconds") invites the
    reader to watch the number, and it will be wrong anyway.
    """
    if seconds is None:
        return "Working out how long this will take"
    if seconds < 45:
        return "Less than a minute left"
    # Round half UP, not Python's default half-to-even: round(2.5) is 2, which
    # would turn two and a half minutes into "About 2 minutes left" and read as
    # an under-promise the moment it slips.
    minutes = int(seconds / 60 + 0.5)
    if minutes <= 1:
        return "About a minute left"
    if minutes < 60:
        return f"About {minutes} minutes left"

    hours, remainder = divmod(minutes, 60)
    if remainder < 8:
        return "About an hour left" if hours == 1 else f"About {hours} hours left"
    if hours == 1:
        return f"About an hour and {remainder} minutes left"
    return f"About {hours} hours and {remainder} minutes left"
