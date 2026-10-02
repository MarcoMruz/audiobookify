# Voices she can pick: Quick, Natural, Expressive

Status: design, 2026-10-02 (revised the same day). Chosen by Marco. Macs to support: M1 and M5.

## Which voice, where

| | Slovak | English |
|---|---|---|
| MacBook | Quick = Piper, **Natural = OmniVoice (default)** | Quick = Piper, **Natural = Kokoro (default)**, Expressive = OmniVoice |
| iPhone alone | **Quick = Piper (default)** | **Quick = Piper (default)**, Natural = Kokoro on the phone |
| iPhone, Mac there | + Natural, made on the Mac | Natural made on the Mac (faster), + Expressive |

- "Mac there": the Mac app reported to iCloud in the last 3 minutes (make-on-Mac spec §1).
  Voices only the Mac has are shown then, and hidden otherwise.
- The Mac leaves while making a phone's book: the book waits ("Waiting for your Mac") and
  carries on when the Mac is back; the voice never changes mid-book.
- OmniVoice's narrator: female, middle-aged, low pitch (English adds an American accent).
  Kokoro's: a female American voice (`af_heart`).

## What she gets

- The confirm screen gains one line, **Voice: Natural ›**, beside Reading speed.
- Tapping it shows one card per voice offered there, each with a **Listen** button (a 10 s
  sample in the book's language) and what it costs her for *this* book on *this* device:
  - **Natural** — "Sounds like a person reading. This book: about 4½ hours on this Mac ·
    ready around 18:40. Leave the Mac on and plugged in. First time: a 3 GB download."
  - **Quick** — "Clear, a little machine-like. This book: about 10 minutes."
  - **Expressive** (English, Mac) — "The most lively reading, and the slowest."
  - On the iPhone, a Mac voice adds "Made on your Mac".
- Her pick is remembered per language and device. A line with one voice offered is hidden.
- No model names anywhere (the no-jargon test gains `omnivoice`, `kokoro`, `torch`).

## Facts this rests on (measured 2026-10-02, M5, 32 GB)

| Engine | Where | Speed (seconds of work per second of audio) | Download |
|---|---|---|---|
| Piper medium | CPU | 0.02 | 63 MB per voice |
| Kokoro v1.0 fp32 ONNX | CPU, 4 threads | 0.19 (int8: 0.42, slower) | 325 MB + 28 MB voices |
| OmniVoice fp16 | Apple GPU (MPS) | 1.0 at 32 steps, 0.5 at 16 steps | 3 GB |

- OmniVoice: 0.6B (Qwen3-0.6B based), Slovak 2,478 h and English 206,061 h of training
  data. Weights CC-BY-NC (non-commercial, fine here). Runs only with **torch 2.8.0 and
  transformers 5.3.0**; newer versions segfault while loading. Batching gives no speed-up
  on MPS. Voice design takes fixed attributes (`female, middle-aged, low pitch`).
- M1 is unmeasured; expect it 2–4× slower than M5 on the GPU.
- Kokoro has no Slovak. It uses espeak-ng IPA, which the kit already ships.
- Mac speech is Python only (`cli/audiobookify/synth.py` `Speaker`: `say`, `sample_rate`,
  `name`); the sidecar's `convert` has no voice field; nothing stores a voice choice.
- iPhone speech goes through `Narrator` (`say`, `sampleRate`); nothing in the kit
  hard-codes 22050 Hz, but tests do.
- Packaging copies the whole `cli/.venv` site-packages into the app (313 MB today).

## Design

### 1. Choices and engines

Choices `quick | natural | expressive` travel in the convert request (`voice`), the
iPhone `ConversionRequest`, `PendingJob` and the make-on-Mac `request.json` (old jobs read
as `quick`). The engine behind a choice depends on the language and is decided in Python
(Mac) and the kit (iPhone), never in the app's views:

| choice | sk | en |
|---|---|---|
| quick | piper | piper |
| natural | omnivoice | kokoro |
| expressive | — | omnivoice |

Remembered per language in UserDefaults; first-time default `natural` on the Mac,
`quick` on the iPhone.

### 2. Mac: OmniVoice and Kokoro behind the same Speaker shape

- `synth.py`: `Speaker` becomes the Piper speaker; `NaturalSpeaker` has the same `say`,
  `sample_rate` (24000) and `name`. `speaker_for(language, voice)` picks one.
- Same voice for the whole book: on first install, design one reference clip per language
  from a fixed sentence with `female, middle-aged, low pitch` (fixed seed), keep it in the
  voices folder, and clone from it for every chunk (`create_voice_clone_prompt` once per
  speaker). Every book in that language sounds like the same narrator.
- Steps: 16 (Marco, 2026-10-02); `defaults write com.marcomruz.audiobookify naturalSteps <n>`
  changes it, sent with every `convert` and `estimate`, never shown to her. Speed presets map to
  OmniVoice's `speed` factor (larger = faster, unlike Piper's length scale).
- Kokoro on the Mac: `kokoro-onnx` (fp32 model, 325 MB + 28 MB voices, downloaded on first
  use), espeak `en-us` through the existing short-path espeak data; 24000 Hz; two workers.
- Model load ~2 s; one speaker per worker; Natural runs one book at a time (GPU bound),
  while Quick keeps two workers.
- Pauses, chunking, loudness (ffmpeg loudnorm, then `aresample` to the speaker's rate) stay.
- Install: torch, torchaudio, transformers, omnivoice are bundled in the app (signed with
  the rest, so no library-validation exception); the 3 GB weights download on her first
  Natural book through the existing `prepare` → `preparing` progress, into the voices folder.
- Pins in `cli/pyproject.toml` as an optional `natural` extra with exact versions.

### 3. iPhone

- Kokoro on the phone for English Natural when the Mac isn't there: `KokoroModel` (ONNX via
  the existing onnxruntime) + style vector from `voices-v1.0.bin`, conforming to `Narrator`;
  24000 Hz; espeak `en-us` IPA from the existing `Phonemizer` mapped to Kokoro's vocabulary;
  chunks split at 510 tokens; one voice loaded at a time (release the other on switch).
  Parity fixture from Python `kokoro-onnx`. 353 MB on her first English Natural book.
- With the Mac there, a Mac voice hands the book over (make-on-Mac spec) with `voice` in
  `request.json`; English Natural goes to the Mac too, as it is faster there.
- The Mac's report gains `macVoices{natural_sk, natural_en, expressive_en: {installed,
  seconds_per_audio_second}}` beside `macSeen`, so the phone shows the Mac's own measured
  time ("Made on your Mac · about 4½ hours · ready around 18:40").

### 4. Time for this book, worked out live on her device

- When the Voice screen opens, the sidecar (Mac) or kit (iPhone) speaks one test passage
  from her book with each installed voice, silently, and times it: `work = characters ÷
  test characters × test seconds`. Each card shows "This book: about 4½ hours · ready around
  18:40"; until the test ends, "Working out how long…". The Mac app never measures: the
  sidecar answers a `estimate{input, chapters, speed}` request with `estimate{quick, natural}`.
- Natural before its download: a cautious figure from the chip (marked "about") and
  "Exact time after the download"; replaced by a live test once installed.
- While making: the existing time-left line, from real progress, gains the clock time
  ("About 3 hours left · ready around 18:40"), so a hot, unplugged or busy Mac shows up.
- iPhone background: the speed it last reached in the background, kept per voice.
- The table below is what was measured on 2026-10-02; the app never shows it.

Expected for a 9-hour audiobook (2026-10-02):

| Device | Quick | Natural 16 steps | Natural 32 steps |
|---|---|---|---|
| M5 | ~11 min (measured) | ~4½ h (measured) | ~9 h (measured) |
| M1 | 20–30 min (estimate) | 9–18 h (estimate) | 18–36 h (estimate) |
| iPhone, app open | <2 h (measured on a Debug build) | Kokoro 8–15 h (estimate) | — |
| iPhone, background | ~3 h (estimate, Release) | Kokoro ~1 day (estimate) | — |

### 5. Listen samples

Two 10 s AAC clips per engine per language, made once from the reference voices and
bundled (~120 KB each). Natural plays before its 3 GB download.

## Order of work (three plans)

1. Mac voices: Piper, Kokoro, OmniVoice; Voice sheet; live times; packaging
   (`docs/superpowers/plans/2026-10-02-mac-natural-voice.md`).
2. Make it on the Mac, with `voice` in the request and `macVoices` in the report.
3. iPhone: Voice line, Kokoro on the phone, Mac voices shown only while the Mac is there.

## Open

- Kokoro on the iPhone: yes; one voice loaded at a time (release the other on switch).
- M1: no test run; the live estimate after the download measures it.
