# Audiobookify for iPhone — design

Status: draft for review · 2026-09-28

## Goal

An iPhone version of Audiobookify for the same single, non-technical reader.
It converts EPUB, text PDF and Markdown into audiobooks **on the phone**, with
the same Piper voices as the Mac, and shares one library, favourites,
listened-to marks and listening position with the Mac through iCloud.

Success:

- A book converted on the phone sounds the same as the same book converted on
  the Mac: same spoken text, same voice, same pauses.
- A book made on either device appears on the other without any action.
- Favourites, listened-to marks and "where I stopped" follow her between
  devices.
- Conversion keeps going when she leaves the app.
- Every rule from `AGENTS.md` / `CLAUDE.md` still holds: offline conversion,
  no jargon, plain-language errors with a next step.

## Decisions

| Question | Decision | Why |
|---|---|---|
| Distribution | **TestFlight** | Easy installs and updates for her. Needs the paid Apple Developer Program. |
| Licence | Stays **GPL-3.0** | Piper and espeak-ng are GPL-3.0. TestFlight runs under App Store terms, which many consider incompatible with GPL-3.0; this risk is accepted knowingly. A public App Store release is out of scope. |
| Converter on iOS | **Shared Swift package `AudiobookifyKit`** | iOS cannot run the Python sidecar or ffmpeg. Embedding Python would need onnxruntime and Piper cross-compiled for iOS Python — fragile and large. |
| Mac converter | **Keeps Python** for now | 430 passing tests. Moving the Mac onto the Swift kit is a later, separate project. |
| Library | **Shared through iCloud Drive** | Books made on either device appear on both. |
| Formats on iPhone | EPUB, text PDF, Markdown | Scanned PDFs (OCR) stay Mac-only. |
| Background | **Keeps going** via `BGContinuedProcessingTaskRequest` | Confirmed in the iOS 26.5 SDK (Xcode 26.6). Requires **iOS 26+**. |
| Resume position | **Yes**, per book, synced | On a phone she listens in short bursts. |

## Structure

```
tts-app/
  cli/        Python converter (Mac engine, unchanged)
  app/        Mac app (library moves to iCloud; Listening moves into kit)
  ios/        iPhone app, SwiftUI, iOS 26+
  kit/        AudiobookifyKit, a Swift package for iOS and macOS
    Reading/    EPUB (zip + XML) · PDF (PDFKit text) · Markdown → Book
    Narrative/  ports of narrative.py (furniture, book matter) and speech.py
    Chunking/   port of chunking.py (sentence/paragraph chunks, pause kinds)
    Language/   port of language.py (Slovak vs English)
    Voice/      Piper via onnxruntime + espeak-ng phonemes
    Audio/      AVFoundation: AAC chapters or M4B with chapter markers
    Library/    audiobook.json read/write (same format as cli/library.py)
    Listening/  favourites, listened-to, position (moved from app/)
  fixtures/   shared sample books + expected spoken text per book
```

The `Book` shape and the `audiobook.json` format are the contracts. Both
converters must produce the same shape and the same file.

Dependencies:

- **onnxruntime**, the official Apple package (MIT).
- **espeak-ng**, compiled as an XCFramework for iOS device, simulator and
  macOS. GPL-3.0; only the `sk` and `en` data are bundled.
- Otherwise Apple frameworks only: PDFKit, AVFoundation, MediaPlayer,
  BackgroundTasks, Foundation (iCloud).

Voices (~63 MB each) are downloaded once from the same Piper catalogue as on
the Mac, with byte-level progress. After that, conversion never touches the
network.

## Conversion

1. **Open.** From the Files app or the share sheet into Audiobookify.
2. **Read.** Parse into `Book(title, author, language, chapters)`. For PDFs,
   apply the same page rules as the Mac: running lines, title page, imprint
   and contents (`book_matter`), with the same positive-evidence rule.
3. **Confirm.** The same four choices as the Mac: chapters, language (detected,
   can be changed), speed, and one file or many.
4. **Speak.**
   - Chunks follow `chunking.py`. Speech fixes follow `speech.py`.
   - espeak-ng produces phonemes. Piper's ONNX model produces samples.
   - Pause lengths match the Mac: sentence 0.30 s, paragraph 0.55 s,
     mid-sentence 0.05 s, after a title 0.45 s.
5. **Write.**
   - Mono AAC through AVFoundation, either one file per chapter or one M4B
     with chapter markers.
   - Loudness is a measured gain toward −18 LUFS, in place of ffmpeg
     `loudnorm`. It must be verified with `ffmpeg -af ebur128` against the
     Mac's result.
6. **Publish.** Write into a hidden local working folder. When complete, move
   it into the iCloud library with an `audiobook.json` that includes the id.

### Running it

- **Limits.** One conversion at a time on the phone. Others are listed as
  "Waiting".
- **Background.** A continued-processing task covers the whole conversion and
  reports progress to the system. The app shows the same honest estimate as the
  Mac (`estimate.py` semantics).
- **Resume.** Each finished chapter is kept. If iOS ends the task, or she
  cancels and restarts, conversion resumes at the next chapter.

## Library and sync

- **Container.** `iCloud.com.marcomruz.audiobookify`, shared by both apps. The
  library is its `Documents` folder, visible in the Files app as
  *Audiobookify*. The folder and manifest format are unchanged.
- **Listing.** Built from `NSMetadataQuery`, so books added or deleted on one
  device appear or disappear on the other.
- **Downloads (iPhone).**
  - A book not yet downloaded shows *In iCloud*.
  - Play downloads it with a progress bar (`startDownloadingUbiquitousItem`).
  - A long-press offers *Keep on this iPhone* and *Remove download*
    (`evictUbiquitousItem`). Removing a download frees space and does not
    delete the book.
- **Writes.** Through `NSFileCoordinator`. Each book folder is written once, by
  the device that made it.
- **Marks and position.**
  - Stored in `NSUbiquitousKeyValueStore`, keyed by the manifest id (fallback:
    folder name). Uses the per-field merge already built on the Mac.
  - Position (`chapter file`, `seconds`, `at`) is one more field, merged by the
    same later-wins rule.
- **Mac migration.**
  - With iCloud available, the Mac moves `~/Music/Audiobookify` into the
    container once, and says so in one plain sentence.
  - Without iCloud, both apps keep a library on the device only and say so
    once.
  - Apple Books handoff and "Show me where it is" work from the new location.
- **Size.** About 28 MB per listening hour at 64 kbps mono.

## iPhone screens

1. **First run.** "Getting the Slovak voice ready", with a real progress bar in
   megabytes.
2. **Library.**
   - A large *Make an audiobook* button.
   - *Making now* and *Waiting* rows while conversions run.
   - *Favourites*, then *My audiobooks*.
   - Rows show *Listened to* and *In iCloud* when they apply.
3. **Book.**
   - Title, author and length.
   - *Play*, or *Continue* when there is a saved place.
   - A chapter list with listened-to marks; tapping a chapter plays it.
   - A secondary row: favourite · listened to · send · remove download.
4. **Confirm.** Chapters, language, speed, one file or many.
5. **Player.**
   - A mini player on every screen; tap for the full player (chapter slider,
     previous / pause–continue / next).
   - Lock Screen, Control Center, headphone and CarPlay control via
     `MPNowPlayingInfoCenter` and `MPRemoteCommandCenter`.
   - The audio session is `.playback`, so audio keeps playing when locked.
6. **Errors.** Plain language with a next step. Wording comes from the
   converter's errors (`errors.py` ported to Swift), never invented in a view.

Wording, playback rules (previous restarts after 3 s, chapter follows playback)
and mark rules are the same as on the Mac, from the shared kit.

## Order of work

Each milestone ends with something that can be seen working.

0. **Feasibility on a real iPhone.**
   - espeak-ng built for iOS.
   - The Slovak voice loaded through onnxruntime.
   - One sentence spoken on the device.
   - Measure realtime factor and peak memory.
   - **Stop and re-plan** if espeak-ng does not build, or if speed is below 3×
     realtime.
1. **Reading rules in Swift.**
   - EPUB, PDF text and Markdown readers, plus narrative, speech, chunking and
     language.
   - A Python script writes `fixtures/expected/*.json` (chapters, then chunks
     with pause kinds, then spoken text) from the sample books. The Swift tests
     must match it exactly.
2. **Voice and audio in the kit.**
   - Tested with `swift test` on macOS.
   - Output checked with `ffprobe` (chapters, sample rate) and `ebur128`
     (loudness).
3. **iPhone app, local library.**
   - Voice download, the convert flow, the player with Now Playing, and resume
     position.
4. **iCloud.**
   - The container and live list, download states and Mac migration.
   - Listening (with position) moved into the kit and used by both apps.
5. **Background conversion and TestFlight.**
   - The continued-processing task, resume by chapter, and the first
     TestFlight build.

## Testing

- **Test first.** As `AGENTS.md` requires: pure Swift logic in the kit with
  `swift test`; Python stays under pytest.
- **Parity.** One fixture set, two implementations. A difference in spoken text
  between Python and Swift is a failing test, not a judgement call.
- **Checked on hardware.** Speed, heat, the Lock Screen, background
  continuation and iCloud between two devices are verified on real hardware.
  What cannot be verified from this machine is listed for a person to check,
  never claimed.

## Risks

| Risk | Mitigation |
|---|---|
| espeak-ng does not build or run on iOS | Milestone 0 before anything else; re-plan if it fails |
| Too slow, or too hot, on the phone | Measured in milestone 0; one conversion at a time; resume by chapter |
| Python and Swift text rules drift | Shared fixtures fail both suites on any difference |
| iCloud Drive download and eviction edge cases | `NSMetadataQuery` states tested on two devices; plain *In iCloud* state |
| GPL-3.0 under TestFlight | Accepted; no public App Store release |
| Her storage plan fills up | ~28 MB/hour; *Remove download*; iCloud quota errors shown in plain words |

## Needed from Marco

- **Before milestone 0.** Her iPhone model, and confirmation it runs iOS 26. A
  free Apple ID is enough for on-device testing.
- **Before milestone 4.** Apple Developer Program membership, with the team
  selected in both Xcode projects (iCloud container + key-value storage;
  TestFlight).

## Out of scope

- Scanned PDF / OCR on iPhone.
- Moving the Mac app onto the Swift converter.
- iPad-specific layout (the iPhone layout runs, unoptimised).
- Public App Store release.
