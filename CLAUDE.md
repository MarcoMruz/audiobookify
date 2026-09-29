# Audiobookify

A macOS app that turns an EPUB, PDF or Markdown file into an audiobook, entirely
on-device. Slovak first, English second. Open source, non-commercial, GPL-3.0.

Built for one non-technical reader. That constraint decides most arguments: if a
choice adds a control, a word of jargon, or a decision she has to make, it needs
to justify itself.

> Working rules — TDD, testing strategy, modularity, style — live in
> **[AGENTS.md](AGENTS.md)**. Read it before changing code.

---

## Layout

```
cli/         the converter: parsing, speech, audio. Python. All the real logic.
  audiobookify/
  tests/                       442 tests
app/         the Mac app: SwiftUI window around the converter (XcodeGen, uses the kit).
  Audiobookify/
  Tests/main.swift             285 assertions
kit/         AudiobookifyKit: the iPhone converter in Swift
  Sources/AudiobookifyKit/     Reading · Voice · Narration · Audio · Library · Conversion
  Sources/abk-convert/         the kit's converter as a command, for comparing with the Mac
  Tests/                       203 tests
ios/         the iPhone app
  Audiobookify/                SwiftUI app (XcodeGen), 47 tests
  VoiceProbe/                  the Milestone 0 speed probe
fixtures/    what Python does, recorded; the Swift port must match it
packaging/   bundle, sign, disk image, notarise
samples/     fixtures + the scripts that generate them
```

## Commands

```bash
# Python: converter + sidecar protocol
cd cli && .venv/bin/python -m pytest tests -q

# Swift: event decoding, file acceptance, phrasing, no-jargon rule (builds with the kit)
cd app && ./run-tests.sh
# Mac app project is generated: cd app && xcodegen generate

# Build and run the app
cd app && xcodebuild -project Audiobookify.xcodeproj -scheme Audiobookify \
    -configuration Debug -derivedDataPath build build
open app/build/Build/Products/Debug/Audiobookify.app

# Swift kit: parity with the Python pipeline, voice
kit/Vendor/build-espeak-ng.sh        # once, after cloning
cd kit && swift test
# Re-record the parity fixtures after changing Python reading code
cd cli && .venv/bin/python ../fixtures/reading/export.py
# Audio fixtures (speed, pauses, names, estimate, loudness via ffmpeg)
cd cli && .venv/bin/python ../fixtures/audio/export.py
# Convert with the kit, and compare its audio with the Mac's (ffprobe + ebur128)
cd kit && swift run -c release abk-convert ../samples/slovak.epub --out /tmp/abk [--single]
bash fixtures/audio/compare.sh

# iPhone app: generate the project, test on the simulator
cd ios/Audiobookify && xcodegen generate && xcodebuild test -project Audiobookify.xcodeproj \
    -scheme Audiobookify -destination 'platform=iOS Simulator,name=iPhone 17e'
# Re-record the library listing fixtures after changing library.py
cd cli && .venv/bin/python ../fixtures/library/export.py

# Full release: build, bundle Python + ffmpeg, sign, disk image
cd packaging && ./build-release.sh

# CLI directly
cd cli && .venv/bin/python -m audiobookify.cli voices --download sk --download en
cd cli && .venv/bin/python -m audiobookify.cli ../samples/slovak.epub --out out --m4b
```

Environment: `cd cli && uv venv --python 3.12 .venv && uv pip install --python .venv/bin/python -e .`

## Architecture

The Swift app owns **no logic**. It draws screens and relays events. Everything
that knows about books, voices or audio lives in Python.

```
SwiftUI app ──newline-delimited JSON over stdin/stdout──> Python sidecar
```

Chosen over localhost HTTP deliberately: no port to collide with, nothing
listening for other software to find, no auth question, and it dies with the
app. The sidecar is long-lived so the voice stays loaded between conversions.

```
book.py       one shape every parser produces: Book(title, author, language, chapters)
language.py   metadata -> text heuristics; Slovak vs English
epub.py       zipfile + lxml off the OPF spine
pdf.py        pypdf text layer -> scanned detection -> OCR fallback
markdown.py   markdown-it -> HTML -> the shared extractor
htmltext.py   shared markup-to-prose extraction (EPUB + Markdown)
narrative.py  what is never read aloud: copyright, page numbers, footnotes, contents
ocr.py        Core Graphics rasterise -> Vision, plus the Slovak repair pass
chunking.py   sentence-aware split; whole sentences, paragraph-aware chunks
speech.py     text as it should be *said*: the places espeak gets it wrong
jobs.py       several conversions at once: the job board and worker pool
library.py    the finished audiobooks: one folder each, with a manifest
voices.py     download ahead of time (with byte progress), offline, updates
synth.py      loads one voice, synthesises chunk by chunk
audio.py      ffmpeg: loudnorm -> mono 64k MP3 / AAC, ffmetadata chapters
estimate.py   progress fraction and honest time remaining
sidecar.py    the JSON protocol the app talks to
cli.py        the same pipeline for humans
errors.py     plain-language errors with a suggested next step
```

---

## Facts that are easy to get wrong

Each of these cost real debugging time. **Do not re-derive them.**

**Kokoro-82M has no Slovak voice.** The original plan specified it. Its
`voices/` directory is English/Spanish/French/Hindi/Italian/Japanese/
Portuguese/Chinese. The engine is Piper, and that is not revisitable without
finding another Slovak voice — there is exactly one (`sk_SK-lili-medium`).

**espeak-ng silently dies if its data path exceeds 160 bytes.** It does not
error usefully: it falls back to a path compiled into the wheel on someone's CI
machine and produces *no audio*. Only reproducible in a bundled app. See
`synth.resolve_espeak_data_dir()` and the shallow copy in `bundle-sidecar.sh`.

**Python breaks its own code signature.** Writing `__pycache__` into a signed
bundle invalidates the seal. Bytecode is pre-compiled before signing and
`PYTHONDONTWRITEBYTECODE=1` is set at runtime.

**Apple's Vision framework has no Slovak OCR.** 30 languages, no `sk`. Slovak
scans use `cs-CZ`, which spells `ľ ť ď` as `l' t' d'` — regular, therefore
reversible. `ocr.repair_slovak()` lifts accuracy 88.3% → 94.2%.

**ffmpeg's concat demuxer resolves relative paths against the list file's own
directory**, not the working directory. Always write absolute paths.

**`loudnorm` leaves the stream at 192 kHz.** Without an explicit `aresample` and
`-ar`, output lands at 48 kHz MP3 / 96 kHz AAC instead of the source rate.

**Two conversions at a time, not more.** Throughput on this 10-core machine
with warmed voices: 0.35 books/s at one worker, **0.52 at two**, 0.40 at three.
End to end, five real books took 20 s at a cap of two and 22 s at three. Past
two, onnxruntime's own threads contend and everything gets slower — raising the
cap converts a stack of books *later*, not sooner, and costs ~400 MB more per
worker. Everything above the cap queues and reports itself as **waiting**, never
as converting. See `jobs.MAX_CONCURRENT`.

**Piper's `length_scale` is a duration multiplier** — larger is *slower*, the
opposite of an intuitive speed number.

**Signing order is not negotiable.** Nested code must be signed before the thing
containing it. Never `codesign --deep` a shipping build.

**Roman numerals are page numbers in lower case and chapters in upper.** `iv`
alone on a line is front-matter pagination; `IV` alone is a chapter heading, and
dropping it leaves the listener with no idea which chapter began. Matching any
run of `ivxlcdm` also eats `mix`, `civil` and `vivid`, so `narrative.py` uses
real roman grammar capped at `l`, lower case only.

**`library.AUDIO_SUFFIXES` is the only list of what counts as audio.** The
sidecar's packaging once hand-rolled a second one and left out `.m4b`, so every
joined audiobook answered the share button with an error about picking a
different *input* file. One list, imported.

**The problem screen cannot be reached from the library pane.** `ContentView`
gives the detail area to `LibraryDetailView` whenever an audiobook is selected,
so `screen = .problem(...)` puts the message where nobody is looking — which is
exactly how a failing share button came to look like a dead one. A failure that
arrives while something is selected goes to `libraryProblem` and appears as an
alert.

**A conversion tidies its working folder before announcing the book.** The
folder is hidden inside the library, so saying "ready to listen to" first means
the app can refresh the library and list a folder that is about to vanish — and
leaves an orphan for good if the app quits in that window.

**espeak-ng already expands numbers, decimals, percentages and roman
numerals — in both languages.** `speech.py` is deliberately not a
number-to-words engine. It is the short list of places espeak is confidently
wrong, each found by phonemising real text through the real voice:
`Chapter XIV` → "chapter **roman** fourteen", `No. 5` → "**no** five",
`Dr. Watson` → "doctor**.** watson" (a full stop inside a name), `3-4` →
"three **dash** four", `$15.50` → "dollar fifteen point five zero",
`napr.` → "nápr" (a nonsense word), `15,50` → "pätnásť **čiarka** päťdesiat",
`10. mája` → "**desať** mája" (cardinal, not ordinal). Verify with
`voice.phonemize()` before adding a rule; most guesses about what is broken
are wrong.

**A chunk must never span a paragraph break.** A chunk carries one
`ends_paragraph` flag, so packing two paragraphs into one chunk turns the
break inside it into *no pause at all* — worse than the uniform gap it
replaced. Caught by listening, not by a test.

**Piper restarts its prosody at every `synthesize()` call.** A sentence split
across two calls arrives as two flat halves with an audible seam, which is why
`MAX_CHUNK_CHARACTERS` is a packing target and `MAX_SENTENCE_CHARACTERS` is the
only real ceiling. Measured across the sample books: the longest real sentence
is 919 characters, and at 400 about 1.2% of Alice's sentences were being cut.

**Apple Books only takes the joined file.** Handed a folder of numbered
chapter files, Books ignores it and Music claims the files as an album, so the
"Add to Apple Books" button appears only for a one-joined-file audiobook. Books
copies what it is given into its own library and leaves the original in
`~/Music/Audiobookify/`, so adding can never overwrite an audiobook.

**Books is opened with `NSWorkspace`, not driven by AppleScript.** An Apple
Event needs `NSAppleEventsUsageDescription` and shows a system consent panel
worded around "controlling another application" — jargon this app cannot
rewrite. Opening the file *with* Books needs no permission and is the same
gesture as double-clicking it.

**Favourites and listened-to marks are keyed on the manifest's `id`**, a
random id stamped when the book is made. Not title+author (every untitled PDF
is "Audiobook" by "Unknown") and not the folder name (the next book of that
title reuses it). Books made before ids fall back to the folder name. Marks
merge per field between Macs, so one Mac's favourite never wipes another's
chapter.

**The Swift reading code is a port, and Python is the reference.** Change
reading behaviour in Python first, re-export the fixtures, then make the Swift
parity tests pass. Never edit a fixture by hand. Two dialect traps are handled
in `kit/.../PyText.swift`: ICU's `\v` is every vertical space (Python's is
U+000B alone), and ICU's `\w` includes combining marks (Python's does not).

**The iOS SDK's libxml2 is 2.9.13; lxml bundles 2.14.** Every recorded EPUB
document still parses to the same text, but a new failure in HTML parity is
the first place to look.

**The kit's loudness is one measured gain, not `loudnorm`.** Piper output
peaks at 0 dBFS and measures about −14.7 LUFS, so a gain of about −3.3 dB
reaches −18 LUFS with the true peak already under −3 dBTP. Measured on
`slovak.epub`: iPhone −18.0 LUFS per chapter against the Mac's −18.5/−18.8.
ffmpeg's `ebur128` over-reads the true peak of tones near a quarter of the
sample rate (it resamples to 192 kHz), so the kit's meter is checked against
the analytic value there.

**A chapter track needs a language label.** AVFoundation looks chapters up
by the listener's languages; an `und` track returned no chapters for
`["sk", "en"]`. The kit labels both tracks with the book's language, so a
player should ask `availableChapterLocales` or use the manifest.

**The voice's memory grows with the longest sentence, not the chapter.**
onnxruntime holds about 1.7 MB per character of the sentence being spoken
and keeps its high point: 355 MB at 150 characters, 1.46 GB at 770 (English
voice, on this Mac). Audio itself goes to disk. Arena shrinkage made it worse
(1.96 GB). See `docs/superpowers/specs/2026-09-29-ios-m2-results.md`.

**Foundation writes accented file names decomposed.** Any `URL`/path write
turns `Soľ` into `Sol` + combining caron on disk; Python writes and reads
them as given (composed), and git stores names composed. The kit names every
file and folder it publishes with `rename(2)` (`ComposedNames`), and composes
every name it reads, so both devices spell a book the same.

**On the iPhone, a book not downloaded is invisible to a directory listing.**
Its files exist only as hidden placeholders. The iCloud library is listed from
`NSMetadataQuery` (`CloudWatcher`, `CloudIndex`), which has the real names and
download states; only the small manifests are fetched.

**The marks are shared because both apps are `com.marcomruz.audiobookify`.**
The key-value store identifier is `$(TeamIdentifierPrefix)` + bundle id, so the
iPhone and the Mac read and write the same store.

**The hooks' `.omc` folders end up wherever the shell was.** Both apps'
`project.yml` exclude `**/.omc/**` and `bundle-sidecar.sh` prunes them; once
they shipped inside the app.

**The iPhone test target does not link the kit.** The host app does; linking
it twice duplicates onnxruntime and `xcodebuild` refuses to build.

**`ebooklib` and PyMuPDF are AGPL** and are deliberately not used.

## Non-negotiables

1. **No network at conversion time.** Voices download ahead of time; converting
   works offline. Proven with all proxies pointed at a dead port.
2. **No jargon in anything the reader sees.** No file paths, model names, voice
   IDs, language codes, or library names. A Swift test enforces this.
3. **Every error is plain language plus a next step.** The converter composes
   them; the app never invents wording for a failure it did not cause.
4. **Four choices, no settings window**: which chapters to read, the language
   (detected, correctable), reading speed, and one-file-or-many.
4b. **Every audiobook is one folder** in `~/Music/Audiobookify/`, whichever
   shape it is inside — chapters as numbered MP3s, or a single M4B. The library
   is simply "the folders in here", so nothing loose is ever written beside
   them. A zip is made only when sharing asks for one.
5. **A scanned book is a progress state**, never an error: "Reading the pages
   first, this book is scanned."
6. **GPL-3.0.** Piper and espeak-ng are GPL. This cannot be closed or sold
   without replacing the speech engine.

## Measured, not estimated

| | |
|---|---|
| Synthesis | 42–49× realtime |
| Reading pace | 156 / 173 / 184 wpm (slower / normal / faster) |
| Loudness | −18.7 LUFS against a −18 target |
| Slovak OCR | 94.2% words (repaired), synthetic fixture |
| Language detection | 9/10 adversarial, 3/3 real books |
| Non-narrative text removed | 0.13% of Alice, 0.04% of Sherlock, 0% of the Slovak samples |
| App bundle | 314 MB; DMG 128 MB |

Numbers in docs come from an actual run. If you change something that moves
one, re-measure it — do not adjust the prose.

## Known gaps

- **Not notarised.** Needs a Developer ID Application certificate (paid Apple
  Developer Program). Only Apple Development identities exist here.
- **arm64 only** — built `ARCHS = arm64` so Intel Macs are refused natively.
- **App Sandbox off**, with the reason in the entitlements file.
- **UI never verified by clicking** — no screen-recording permission here.
- **One Slovak voice exists**, finetuned from an English one.
- **PDF chapter splitting is weak** without bookmarks: fixed 25-page "Parts".
- **OCR reading order is single-column.**
- **iCloud runs only on Macs registered to the team** (`TBW9DM524F`). The
  release is signed "Apple Development" with a team provisioning profile, not
  Developer ID, and is not notarised. Register a new Mac in the developer
  account, then rebuild.
