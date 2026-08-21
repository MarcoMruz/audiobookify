# Phase 1 — Offline audiobook CLI prototype (Slovak-first)

Turns an EPUB, PDF or Markdown file into an audiobook on an Apple Silicon Mac. Slovak and
English. Once the voice has been downloaded, converting a book needs **no
network connection at all** — verified, not assumed (see *Offline*).

This is the **validation prototype**, not the app. Its job is to prove the
pipeline works and produce the numbers Phase 2's SwiftUI shell is built on.

---

## Why not Kokoro

The original plan specified Kokoro-82M on MLX. **Kokoro has no Slovak voice.**
Its downloaded `voices/` directory contains American and British English,
Spanish, French, Hindi, Italian, Japanese, Portuguese and Chinese — and nothing
else. With Slovak as the primary language, Kokoro was not a candidate.

The engine is now **Piper** (`piper-tts` 1.7.0), which has a Slovak voice and 38
other languages. Beyond making Slovak possible at all, the switch removed
`mlx-audio`, `mlx`, `misaki`, `spaCy`, `torch` and `transformers` — several
gigabytes of dependencies — leaving `onnxruntime`. The whole virtualenv is now
**207 MB across 19 packages**, which makes Phase 4 bundling far simpler.

Piper also turned out to be **more than twice as fast**: 42–48× realtime against
Kokoro's measured 17.8×.

---

## Install

```bash
cd cli
uv venv --python 3.12 .venv
uv pip install --python .venv/bin/python -e .
```

Python 3.10+ works. The 3.12 pin that the Kokoro build required is gone — it
existed only because `misaki` capped at `<3.13`.

`ffmpeg` and `ffprobe` must be on `PATH`.

## Use

```bash
# ONE-TIME, needs internet: fetch the voices so everything later works offline
.venv/bin/python -m audiobookify.cli voices --download sk --download en

# Convert. Language is detected; the right voice is chosen automatically.
.venv/bin/python -m audiobookify.cli kniha.epub --out out

# Single M4B with chapter markers, cover art and metadata
.venv/bin/python -m audiobookify.cli kniha.epub --out out --m4b

# Check for newer voices (safe with no connection — it just says so)
.venv/bin/python -m audiobookify.cli voices --check-updates
```

### `convert` flags

| Flag | Default | What it does |
|---|---|---|
| `input` | — | Path to a `.epub`, `.pdf` or `.md` |
| `-o`, `--out` | `out` | Output directory |
| `--speed` | `normal` | `slower` / `normal` / `faster` |
| `--language` | auto | Override detection: `sk` or `en` |
| `--m4b` | off | One M4B with chapters instead of a zip of MP3s |
| `--offline` | off | Refuse to download a missing voice rather than fetching it |
| `--voice-dir` | app support dir | Where voices live |
| `--parse-only` | off | Report structure and exit |
| `--stats-json` | — | Write the timing report as JSON |
| `--max-chapters` / `--max-characters` | all | Prototype testing only |

### Reading speed

There is **exactly one Slovak voice in existence** for Piper
(`sk_SK-lili-medium`), so a "pick a voice" control would have nothing to offer a
Slovak book. Speed replaces it. Measured on the Slovak fixture:

| Preset | Measured pace |
|---|---|
| `slower` | 156 wpm |
| `normal` | **173 wpm** |
| `faster` | 184 wpm |

Commercial audiobook narration sits around 150–165 wpm, so `normal` is at the
brisk end of normal and `slower` is the comfortable long-listening setting.

## Tests

```bash
.venv/bin/python -m pytest tests -q     # 179 passing
```

---

## Offline behaviour

This is the part worth being precise about, because it is the promise the app
makes.

| Situation | What happens |
|---|---|
| Voice already downloaded, no connection | **Converts normally.** |
| Voice missing, no connection | Plain-language message: *"The reading voice hasn't finished downloading yet."* Exit code 2. |
| Update check, no connection | *"Couldn't check for updates right now — no connection. Books can still be made with the voices already installed."* Never raises. |
| Voice republished upstream | `voices --check-updates` reports it. It never downloads behind your back. |
| Download interrupted | Partial files are deleted, so a half-written voice can never fail later at synthesis time. |

**How the offline claim was verified**, rather than assumed: a full conversion
was run with `HTTP_PROXY`, `HTTPS_PROXY` and `ALL_PROXY` all pointed at a dead
port (`127.0.0.1:9`) and `HF_HUB_OFFLINE=1`. It completed at 45.6× realtime and
produced correct audio. There are also no networking imports anywhere in
`audiobookify/` outside `voices.py`.

Voices live in `~/Library/Application Support/Audiobookify/voices/`, outside the
code, so they survive app updates and the bundle stays read-only.

---

## Verified library surface

Checked against the *installed* packages, not from documentation.

| Package | Version | Notes |
|---|---|---|
| `piper-tts` | 1.7.0 | GPL-3.0-or-later, `requires-python >=3.9` |
| `onnxruntime` | 1.29.0 | The only heavyweight runtime dependency |
| `pypdf` | 6.16.1 | |
| `markdown-it-py` | 4.2.0 | MIT, 0.46 MB, one tiny dependency (`mdurl`) |
| `lxml` | 6.1.2 | |
| `ffmpeg` | 8.1.1 | |

Notes from reading the installed code:

- `PiperVoice.load()` takes the `.onnx` path; `synthesize()` returns an
  **iterable of `AudioChunk`**, each with `.audio_float_array` and
  `.sample_rate`. You must iterate and concatenate.
- `SynthesisConfig.length_scale` is a **duration multiplier** — larger is
  *slower*, which is the opposite of an intuitive "speed" number.
- **espeak-ng phoneme data ships inside the wheel** (`piper/espeak-ng-data`), so
  synthesis needs nothing from the network or the system.
- The Slovak voice is 22.05 kHz, single speaker, trained on a CC0 dataset, and
  finetuned from the US English `lessac` voice.
- `ebooklib` is still avoided (AGPL-3.0); EPUB is read with stdlib `zipfile` +
  `lxml` off the OPF spine.

## How the pieces fit

```
book.py       one shape for every parser: Book(title, author, language, chapters)
language.py   metadata -> text heuristics; decides Slovak vs English
voices.py     download ahead of time, work offline, check for updates
epub.py       zipfile + lxml off the OPF spine; nav/NCX chapter titles
pdf.py        pypdf text layer -> scanned classification -> OCR fallback
markdown.py   markdown-it -> HTML -> the same extractor the EPUB reader uses
htmltext.py   shared markup-to-prose extraction
ocr.py        Core Graphics rasterise -> Vision, plus the Slovak repair pass
chunking.py   sentence-aware split, Slovak abbreviations and ordinals
synth.py      loads one voice, synthesises chunk by chunk, times everything
audio.py      ffmpeg: loudnorm -> mono 64k MP3 / AAC, ffmetadata chapters
cli.py        `convert` and `voices` subcommands, progress, timing report
errors.py     plain-language errors with a suggested next step
```

---

## Markdown

Markdown is rendered to HTML and then read with the same extractor the EPUB
reader uses. Writing a second parser out of regexes would have been a second
thing to get subtly wrong; the hard question — "what counts as a paragraph" —
was already answered.

Accepted: `.md`, `.markdown`, `.mdown`, `.mkd`.

**Chapters** come from headings. Several `#` headings split on those; a single
`#` acting as a title followed by several `##` splits on the `##`; anything
else is one run of prose. A heading with almost nothing under it is folded into
the section above rather than becoming a chapter of its own.

**Front matter** (`---` or `+++`) supplies `title`, `author` and `language`, and
is never read aloud. It is parsed with a small line reader rather than a YAML
library — three strings do not justify the dependency, and anything unrecognised
is simply skipped.

**What is deliberately not spoken**, because it would be gibberish:

| In the file | Read aloud |
|---|---|
| ` ```code blocks``` ` | nothing — skipped entirely |
| `[the report](https://…)` | "the report" — the URL is dropped |
| `![alt](image.png)` | nothing |
| `**bold**`, `*italic*` | the words, without the markers |
| `- list items` | the items, without the bullets |
| `> quotations` | the text |
| tables | cell text, with breaks so cells don't run together |

Inline `` `code` `` *is* kept, because it is usually one ordinary word.

---

## Slovak-specific work

### Language detection

The language is worked out automatically, in this order:

1. an explicit override (`--language`, or the picker in the app),
2. the book's own metadata — `dc:language` in EPUB, `/Lang` in PDF,
3. reading the words.

`dc:language` is trusted when present because a publisher saying "this is
Slovak" beats a guess, but publishers get it wrong often enough that the text is
consulted whenever metadata is missing or names a language we cannot voice. A
scanned PDF has no metadata at all, so it always takes the third path — the
language is guessed from the OCR'd text.

The text detector:

- treats **ä č ď ĺ ľ ň ô ŕ š ť ž** as conclusive — none occur in English;
- treats plain acute accents (**á é í ó ú ý**) as *supporting evidence only*.
  An earlier version treated them as conclusive, which sent any English book
  containing the word "café" to the Slovak voice. A test now pins this.
- otherwise compares Slovak against English function words, ignoring the ones
  both languages share (`a`, `i`, `to`, `so`, `on`, `by`, `no`).

This correctly identifies Slovak prose that contains **no** Slovak-specific
letters at all, which is the case the character test cannot reach.

Two rules exist because measurement found them, not because they were
anticipated. Both matter: **a wrong language reads the entire book in the wrong
accent and mispronounces nearly every word.**

- **One Slovak letter is not enough.** English prose quoting a single Slovak
  word (`she said "ďakujem"`) was flipping the whole book to the Slovak voice.
  At least two distinct marked words are now required, and three unless they are
  a meaningful share of the text.
- **A small but one-sided signal is still a signal.** Short Slovak typed without
  diacritics had too few marker words to clear the confidence threshold and fell
  through to English. If one language has several markers and the other has
  none, that now decides.

Measured on ten deliberately adversarial passages: **9/10 correct** (the miss is
a short English passage quoting two Slovak words). All three real sample books
are correct. In practice detection runs over roughly 6,000 characters of real
book text, where these edge cases are a rounding error.

**If it is ever wrong, the app lets you change it** — the book-ready screen
shows the detected language with "Change this if it doesn't sound right." The
CLI equivalent is `--language sk|en`.

### Chunking

Slovak abbreviates far more heavily than English, and several abbreviations end
mid-clause (`napr.`, `t. j.`, `s. r. o.`, `resp.`, `str.`). Slovak also writes
ordinals as digit-plus-period (`19. storočie`, `3. kapitola`). Both would
otherwise be read as sentence ends and shred the prose. Both are handled and
tested.

### OCR — an honest compromise

**Apple's Vision framework has no Slovak recogniser.** Verified on this machine:
`supportedRecognitionLanguages()` at the accurate level returns 30 languages,
and Slovak is not among them. Czech is, and is the closest available relative.

Slovak scans are therefore recognised with **`cs-CZ` plus `en-US`**. Measured
against a Slovak fixture with known ground truth (137 words, deliberately
seeded with every letter Slovak has and Czech does not):

| Recogniser | Word accuracy | Character accuracy |
|---|---|---|
| `en-US` only (baseline) | 86.86% | 83.73% |
| `cs-CZ` + `en-US`, raw | 88.32% | 83.73% |
| **`cs-CZ` + `en-US`, repaired** | **94.16%** | **94.81%** |

The repair pass exists because the Czech recogniser's failure is *systematic*:
having no `ľ`, `ť` or `ď` glyph, it spells them the way Czech typography once
did — `l'`, `t'`, `d'`. That substitution is completely regular and therefore
completely reversible, and no genuine Slovak word has an apostrophe after those
letters, so nothing legitimate is damaged.

What remains unfixable by substitution:

- accents Vision drops outright (`dávno` → `davno`, `veľký` → `velký`)
- `ĺ` and `ŕ`, which both come back as `í` (`Stĺp` → `Stíp`, `vŕba` → `víba`)

Both would need a Slovak lexicon to correct. **A ~94% word accuracy scan will be
audibly wrong here and there.** For text-layer PDFs and EPUBs — the common case
— none of this applies and the text is exact.

---

## Measured results

From actual runs on this machine (M1 Apple Silicon, 32 GB — note the brief said
16 GB; `sysctl hw.memsize` reports 34359738368). Nothing estimated.

### Speed

| Run | Input | Synthesis | Audio | Realtime factor |
|---|---|---|---|---|
| Slovak EPUB → MP3 zip | 2 chapters, 2,446 chars | 3.8 s | 2 min 41 s | **42.1×** |
| Slovak EPUB → M4B | same | 3.4 s | 2 min 41 s | **47.8×** |
| Slovak scanned PDF → MP3 | OCR first | 1.0 s | 48 s | 49.0× |
| Offline run (network blocked) | 1 chapter | — | 1 min 21 s | 45.6× |

At ~45×, a 10-hour audiobook is roughly **13 minutes** of work. Voice load is
0.3 s. The one-time Slovak voice download took 31 s.

### Output

| Check | Result |
|---|---|
| MP3 | `mp3, 22050 Hz, mono, 64 kbps` ✅ |
| M4B | `aac, 22050 Hz, mono`, chapters with Slovak titles ✅ |
| M4B metadata | title / artist / genre ✅ |
| Integrated loudness | **−18.7 LUFS** against a −18 target ✅ |
| Language detection | Slovak, from both EPUB metadata and OCR'd scan ✅ |
| Size | ~30 MB per hour of audio |

**Voice quality is not assessed here.** Whether `lili` is pleasant for eight
hours is a listening judgement. Samples are in `cli/out/` for exactly that.

---

## Licensing

The project is **open source, non-commercial, published on GitHub**, which
dissolves the GPL problem that blocked the previous design. Under the earlier
closed direct-download plan, espeak-ng and `phonemizer-fork` were distribution
blockers; here they are simply normal dependencies.

| Component | Licence | Status |
|---|---|---|
| `piper-tts` | GPL-3.0-or-later | Fine — the app must be GPL-3.0 too |
| espeak-ng (bundled in the piper wheel) | GPL-3.0 | Fine, same reason |
| `sk_SK-lili-medium` voice | model trained on a **CC0** dataset | Fine |
| `onnxruntime` | MIT | Fine |
| `pypdf` | BSD-3-Clause | Fine |
| `lxml` | BSD-3-Clause | Fine |
| `pyobjc` | MIT | Fine |
| Apple Vision / Core Graphics | System frameworks | Fine, nothing bundled |
| ffmpeg (Homebrew) | GPL-3.0 (`--enable-gpl`) | **Fine now** — no LGPL rebuild needed |

**The consequence to accept deliberately: because Piper and espeak-ng are
GPL-3.0, this project must be released under GPL-3.0.** For an open-source
non-commercial tool that is a natural fit, but it is a real constraint — the
code cannot later be closed or sold without replacing the TTS engine.

Add a `LICENSE` file containing GPL-3.0 before publishing.

---

## Open risks

1. **One Slovak voice, and it is a finetune of an English one.** If `lili`
   sounds wrong to a native ear, there is no second option in Piper. The only
   alternative found was a brand-new Chatterbox Slovak finetune with zero
   downloads and a 0.5B-param model — far heavier and unproven.
2. **Slovak OCR is ~94%, not ~100%.** Fine for text PDFs and EPUBs; audibly
   imperfect for scans. See the OCR section.
3. **The OCR fixture is synthetic.** Clean 200 DPI rendered text, not a
   photographed page with skew, shadow and JPEG noise. A real Slovak scan should
   be tested before Phase 2 relies on this path.
4. **PDF chapter splitting is weak.** With no bookmarks — always the case for
   scans — pages are grouped into fixed 25-page "Parts".
5. **OCR reading order is single-column.** Two-column scans will interleave.
6. **Slovak number and abbreviation pronunciation is unverified.** espeak-ng
   drives Slovak phonemisation; how it reads dates, currency and long numbers in
   Slovak has not been checked by ear.
7. **Whole-book memory is untested.** A pathological single-chapter book has not
   been tried.
