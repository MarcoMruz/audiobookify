# iOS Milestone 2 results: voice and audio in the kit

Measured 2026-09-29 on this Mac (arm64), with `bash fixtures/audio/compare.sh` and `abk-convert` built in release. Mac = the Python converter (ffmpeg `loudnorm`, MP3/M4B). iPhone = `AudiobookifyKit` (one measured gain, AAC through AVFoundation). All numbers come from ffprobe and ffmpeg `ebur128`.

## Chapter files

| Book | Chapter | Mac s | iPhone s | Mac LUFS | iPhone LUFS | Mac dBTP | iPhone dBTP |
|---|---|---|---|---|---|---|---|
| slovak.epub | Prvá kapitola | 85.15 | 84.85 | −18.8 | −18.0 | −4.2 | −3.5 |
| slovak.epub | Druhá kapitola | 83.21 | 82.85 | −18.5 | −18.0 | −3.5 | −3.4 |
| ukazka.md | Kapitola XIV | 31.89 | 31.49 | −18.2 | −18.0 | −3.4 | −3.6 |
| ukazka.md | Kapitola XV | 17.53 | 17.93 | −18.2 | −18.0 | −3.5 | −3.7 |

iPhone files: `aac`, 22050 Hz, mono, 64 kbps constant. Durations differ by under 2.3%, because Piper's noise changes each run.

## Joined file

| Book | Mac s | iPhone s | Mac LUFS | iPhone LUFS | Mac dBTP | iPhone dBTP | Chapters |
|---|---|---|---|---|---|---|---|
| slovak.epub | 167.80 | 167.88 | −18.3 | −18.0 | −3.5 | −3.1 | 2 / 2, same titles |
| ukazka.md | 49.50 | 49.41 | −18.0 | −18.0 | −3.5 | −3.9 | 2 / 2, same titles |

The iPhone's chapter marks start exactly on the manifest's running total (85.02 s, 31.75 s).

## Memory

Audio never sits in memory: samples go to disk as they are made. `MemoryTests` pins this for the spool and the encoder (under 8 MB growth for 3 minutes of audio). **The voice model's working memory, though, grows with the longest sentence.** It does not grow with chapter length, and it stays at its high point afterwards.

| Measured | Peak footprint |
|---|---|
| `abk-convert` on ukazka.md (Slovak, short) | 325 MB resident |
| `abk-convert` on alice.epub (English, 12 chapters, 2 h 26 min) | 1.50 GB (1.38 GB resident) |
| English voice, one 150-character sentence | 355 MB |
| English voice, one 380-character sentence | 697 MB |
| English voice, one 770-character sentence | 1.46 GB |
| Same, with onnxruntime's arena shrinkage | 1.96 GB (worse; not used) |

Over the Alice run, memory rose and fell between 0.6 and 1.36 GB with the sentences, and did not climb. Extrapolated, a sentence at the 1000-character ceiling (`MAX_SENTENCE_CHARACTERS`) needs about 1.9 GB. That is safe on the Mac, but may be too much for an iPhone, especially in the background. Reducing it means cutting long sentences, which changes how they sound compared with the Mac. That decision is open for Milestone 3, to be measured on the phone first.

## Still to check on the phone

- Speed and heat on a real iPhone for a whole book. Milestone 0 measured 8.7× realtime for one paragraph.
- Chapter display in the iPhone's own player (Milestone 3).
