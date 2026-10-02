# A Natural voice next to the Quick one

Status: design, 2026-10-02. Chosen by Marco: Mac adds OmniVoice, iPhone adds Kokoro for
English, she picks per book on the confirm screen; **Quick** is the first-time choice;
Natural is a female, middle-aged, low voice. Macs to support: M1 and M5.

## What she gets

- The confirm screen gains one line, **Voice: Quick ›**, beside Reading speed.
- Tapping it shows two cards, each with a **Listen** button (a 10 s sample in the book's
  language) and what the choice costs her for *this* book on *this* device:
  - **Natural** — "Sounds like a person reading. This book: about 4½ hours on this Mac.
    Leave the Mac on and plugged in. First time: a 3 GB download."
  - **Quick** — "Clear, a little machine-like. This book: about 10 minutes."
- Her pick is remembered per language. Slovak on the iPhone has only Quick, so no line shows.
- No model names anywhere (the no-jargon test gains `omnivoice`, `torch`).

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

### 1. One voice choice, two names

`VoiceChoice` = `quick | natural`, in Python and Swift, travelling in the convert request
(`voice`), in iPhone `ConversionRequest`, and in `PendingJob` (old jobs read as `quick`).
Stored per language in UserDefaults on each device; default `quick`.

### 2. Mac: OmniVoice behind the same Speaker shape

- `synth.py`: `Speaker` becomes the Piper speaker; `NaturalSpeaker` has the same `say`,
  `sample_rate` (24000) and `name`. `speaker_for(language, voice)` picks one.
- Same voice for the whole book: on first install, design one reference clip per language
  from a fixed sentence with `female, middle-aged, low pitch` (fixed seed), keep it in the
  voices folder, and clone from it for every chunk (`create_voice_clone_prompt` once per
  speaker). Every book in that language sounds like the same narrator.
- Steps: 16 (Marco, 2026-10-02); `defaults write com.marcomruz.audiobookify naturalSteps <n>`
  changes it, sent with every `convert` and `estimate`, never shown to her. Speed presets map to
  OmniVoice's `speed` factor (larger = faster, unlike Piper's length scale).
- Model load ~2 s; one speaker per worker; Natural runs one book at a time (GPU bound),
  while Quick keeps two workers.
- Pauses, chunking, loudness (ffmpeg loudnorm, then `aresample` to the speaker's rate) stay.
- Install: torch, torchaudio, transformers, omnivoice are bundled in the app (signed with
  the rest, so no library-validation exception); the 3 GB weights download on her first
  Natural book through the existing `prepare` → `preparing` progress, into the voices folder.
- Pins in `cli/pyproject.toml` as an optional `natural` extra with exact versions.

### 3. iPhone: Kokoro for English Natural

- `KokoroModel` (ONNX via the existing onnxruntime) + `KokoroVoice` (style vector picked by
  token count from `voices-v1.0.bin`), conforming to `Narrator`; 24000 Hz; espeak `en-us`
  IPA from the existing `Phonemizer`, mapped to Kokoro's vocabulary; long chunks split at
  510 tokens. Voice: a female American voice (`af_heart`, confirm by ear).
- Parity: a fixture from Python `kokoro-onnx` (phonemes, token ids, sample count) pins it.
- Download 353 MB on her first English Natural book, through the existing voice fetch.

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

## Order of work

1. Python: `VoiceChoice`, `NaturalSpeaker`, reference voice, `voice` in the convert request,
   install + progress, estimate. Tests first; real-model tests skip without the weights.
2. Mac app: Voice line + sheet in `BookReadyView`, remembered choice, Listen, no-jargon.
3. Packaging: bundle and sign the natural extra; DMG size measured.
4. M1 run: measure, fix the M1 factor.
5. Kit: Kokoro narrator + parity fixture; iPhone Voice line for English.

## Open

- Kokoro on the iPhone: yes; one voice loaded at a time (release the other on switch).
- M1: no test run; the live estimate after the download measures it.
