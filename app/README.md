# Phase 2 — the Mac app

A SwiftUI window around the validated Phase 1 pipeline. The converter runs as a
child process; the app never imports Python, never sees a model, and never
shows the reader a file path.

## Build and run

```bash
cd app
xcodebuild -project Audiobookify.xcodeproj -scheme Audiobookify \
           -configuration Debug -derivedDataPath build build
open build/Build/Products/Debug/Audiobookify.app
```

```bash
./run-tests.sh          # Swift logic tests
cd ../cli && .venv/bin/python -m pytest tests -q     # Python + sidecar tests
```

In development the app finds the converter in `cli/.venv`. Phase 4 will bundle a
frozen interpreter at `Contents/Resources/sidecar`, which `SidecarLocator`
already prefers — so that transition needs no code change.

## How the two halves talk

Newline-delimited JSON over the child process's stdin and stdout.

```
app  ──► {"command":"convert","input":"…","output_dir":"…","speed":"normal"}
     ◄── {"event":"stage","stage":"reading","message":"Opening the book"}
     ◄── {"event":"parsed","title":"…","chapters":2,"language":"sk"}
     ◄── {"event":"progress","fraction":0.41,"seconds_remaining":94.2}
     ◄── {"event":"done","outputs":["…"],"audio_seconds":161.0}
```

Chosen over a localhost HTTP server on purpose: no port to collide with, nothing
listening for anything else on the machine to find, no authentication question
to get wrong, and the process dies with its parent.

Two details that matter more than they look:

- **Reads are buffered until a newline.** A pipe hands you bytes, not lines, and
  splits wherever it likes. Decoding whatever arrived is the classic way this
  protocol breaks; `Sidecar.ingest` accumulates and emits only whole lines.
- **`cancel` is handled on the sidecar's reader thread**, not queued behind the
  work. A conversion occupies the executing thread for minutes, so a cancel that
  can only be read once it finishes is not a cancel. Measured response: **0.47s**.

Unknown event names decode to `.unknown` instead of throwing, so a newer
converter can add events without breaking an older app.

## What the reader can actually change

Exactly two things, as agreed:

The first-run voice download shows a **real progress bar** with megabytes
downloaded, not a spinner: the voice is ~63 MB, and an indeterminate spinner is
indistinguishable from a hung app on a slow connection.

| Control | Options |
|---|---|
| What to read | A checkbox per chapter, all ticked by default, with All / None |
| This book is in | Slovak · English |
| Reading speed | Slower · Normal · Faster |
| Save as | One file per chapter · Join into one file |

Every chapter is ticked when a book opens, because converting the whole book is
what almost everyone wants and an empty list would make the common case the most
work. The list is **as tall as its rows need** and scrolls only when it would
otherwise crowd out the controls beneath it — a two-chapter book gets a
two-row box, not a half-empty one. The cap is a share of the pane rather than a
fixed number of points, so a taller window shows more of a long book;
`ChapterListLayout` holds that rule and is unit tested. Each row shows a rough length so she can judge what to leave out; the
estimate comes from character count at the measured 173 wpm, and on a real
chapter it predicted 20 s against 19.79 s actual. "Make the audiobook" is
disabled while nothing is ticked, and the converter refuses an empty selection
in plain language rather than producing an empty file.

The one-file-or-many choice applies to **the chapters she chose**, not the whole
book.

Language is **detected**, not asked — but it is shown, and it can be corrected.
It is presented as a fact already worked out ("This book is in: Slovak") with
the line "Change this if it doesn't sound right", rather than as a question she
has to answer. Getting it wrong reads the whole book in the wrong accent, so it
has to be visible and fixable; it should not feel like a setting.

The voice follows from the language. There is no settings window.

## Converting several books at once

Dropping a book queues a **job** and hands the window straight back, so another
book can be dropped in immediately. Two convert at a time and the rest wait.

That number is measured, not chosen. Throughput with warmed voices is 0.35
books/s at one worker, **0.52 at two**, and 0.40 at three; five real books took
20 s at a cap of two against 22 s at three. Past two, onnxruntime's own threads
contend, so raising the cap makes a stack of books finish *later* while using
~400 MB more per worker.

The sidebar keeps three separate sections, because **being made and waiting to
be made are different things**:

| Section | What it holds |
|---|---|
| **Making now** | Books a worker is actually reading, with a progress bar, the current chapter and time remaining |
| **Waiting** | Queued books — a clock, no bar, and "Next to be made" or "Waiting — 3rd in line" |
| **Just finished** | Settled jobs, with a Clear to tidy them away |

A waiting book never shows a spinner or a progress bar. Nothing is happening to
it yet, and an animation would say otherwise — a bar stuck at zero reads as a
stalled conversion.

The position shown is the book's index in the list being drawn, not the number
the converter last sent. The converter announces each moved job as its own
event, so for a few milliseconds its numbers can disagree with each other and
two books could both claim to be next; numbering from the drawn list cannot
produce that.

There is no longer a full-window "converting" screen. A conversion is something
happening in the background, not something the reader has to sit and watch, so
the window stays free for queueing another book or browsing the library.

The converter reports each job's **entire state** on every change rather than a
stream of deltas, so the app simply replaces what it holds by id and can never
drift out of sync.

## The library

The window is a `NavigationSplitView`. The sidebar lists finished audiobooks,
newest first, with "Make an audiobook" pinned at the top — so a first run with
an empty library still opens on the thing the reader came to do.

Every audiobook is **one folder** in `~/Music/Audiobookify/`: chapters as
numbered MP3s, or a single M4B, each with an `audiobook.json` recording title,
author, chapters and length. Listing the library therefore never opens an audio
file. A book whose manifest is missing or damaged is still listed, read from the
files on disk — vanishing from the library is a far worse failure than showing
less detail.

Selecting an audiobook shows it in the detail pane with "Send to my phone" and
"Show me where it is". A conversion in progress always wins over a selection:
browsing the library must not hide the progress the reader is waiting on.

Converting the same book twice produces `Title (2)` rather than overwriting.

## Screens

`SettingUp` → `WaitingForBook` → `BookReady` → `Working` → `Finished`, with
`Problem` reachable from anywhere. Each is its own small view; `ContentView`
only switches between them.

Wording rules that are enforced by a test, not just intended:

- A scanned book shows **"Reading the pages first, this book is scanned"** as a
  progress state. It is normal, not a failure, and never styled as an error.
- Time remaining is deliberately coarse — "About 3 minutes left", never
  "3:47". False precision invites watching the number, and it is a guess.
- No estimate is shown at all until enough work has happened to make an honest
  one; until then it says "Working out how long this will take".
- Errors come from the converter already written for a person, with a
  suggestion attached. The app never invents wording for a failure it did not
  cause, and a Python traceback goes to stderr where the reader will not see it.

## Verified

| Check | Result |
|---|---|
| `xcodebuild` | **BUILD SUCCEEDED**, no errors or warnings |
| App launches and spawns the converter | ✅ |
| No orphan converter process after quit | ✅ |
| Swift logic tests | **42 passing** |
| Python + sidecar tests | **179 passing** |
| Sidecar survives malformed input, unknown commands, repeated errors | ✅ |
| Cancel mid-conversion | ✅ 0.47s |
| Progress fractions monotonic, reaching 1.0 | ✅ |
| Full run through the app's own sidecar path | ✅ M4B with correct Slovak chapter markers |

Sidecar tests drive a **real subprocess**, not a mock — mocking the process
boundary would skip the parts most likely to break: buffering, flushing, and
staying alive after an error.

## Known gaps, for Phase 3 and 4

1. **No "Send to Phone" yet.** That is Phase 3, including checking whether
   LocalSend actually registers a share-sheet extension rather than assuming it.
3. **App Sandbox is off**, with the reason written in the entitlements file: the
   child process and bundled ffmpeg need `com.apple.security.inherit` on
   correctly-signed nested executables, which cannot be verified until Phase 4
   assembles the real bundle. Not required for direct download, but revisit it.
4. **No Developer ID certificate on this machine** — only Apple Development.
   Signing and notarising in Phase 4 needs a Developer ID Application
   certificate, which requires a paid Apple Developer Program membership.
5. **The UI was verified by building, launching and testing its logic**, not by
   automated clicking. Screen recording and accessibility permissions are not
   granted to this terminal, so there is no screenshot. Worth a human pass.
6. **The window is fixed at one job at a time.** No queue for several books.
