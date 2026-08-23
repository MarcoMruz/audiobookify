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
  tests/                       285 tests
app/         the Mac app: SwiftUI window around the converter.
  Audiobookify/
  Tests/main.swift             162 assertions
packaging/   bundle, sign, disk image, notarise
samples/     fixtures + the scripts that generate them
```

## Commands

```bash
# Python: converter + sidecar protocol
cd cli && .venv/bin/python -m pytest tests -q

# Swift: event decoding, file acceptance, phrasing, no-jargon rule
cd app && ./run-tests.sh

# Build and run the app
cd app && xcodebuild -project Audiobookify.xcodeproj -scheme Audiobookify \
    -configuration Debug -derivedDataPath build build
open app/build/Build/Products/Debug/Audiobookify.app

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
chunking.py   sentence-aware split; Slovak abbreviations and ordinals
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
| App bundle | 313 MB; DMG 128 MB |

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
