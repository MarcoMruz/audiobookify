# iOS Milestone 0 — results

Phone: iPhone 16 Pro Max, iOS 26. Voice: sk_SK-lili-medium. Paragraph: 312 characters.

| Run | Realtime factor | Audio | Synthesis | Voice load | Peak memory |
|---|---|---|---|---|---|
| 1 | 8.7× | 16.7 s | 1.9 s | 0.8 s | 216 MB |

One run was measured, not the three the plan asked for. The margins are wide
enough that a spread between runs would not change the decision.

For comparison: the same app in the iPhone 17e simulator on this Mac ran at 7.8–9.5×
(peak 225 MB); the Mac converter runs at 42–49×.

Parity with Piper (kit tests): phonemes identical for all 10 fixture sentences,
both voices and alternating voices; ids identical.
Sounds like the Mac voice (by ear): not recorded.

## Gate

- espeak-ng builds and runs on iOS: **yes**
- Realtime factor ≥ 3×: **yes** (8.7×)
- Peak memory under 300 MB: **yes** (216 MB)

Decision: **go to Milestone 1**. At 8.7× a one-hour book takes about seven minutes
to convert on the phone, well inside what background conversion can carry.
