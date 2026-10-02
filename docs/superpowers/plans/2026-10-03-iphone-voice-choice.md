# iPhone Voice Choice (Plan A: voices through the Mac) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On the iPhone she picks Quick, Natural or Expressive for a book; the Mac's voices are offered while the Mac is there and the book is made on the Mac in that voice.

**Architecture:** The choice and the "which voices are offered" rule live in the kit, as pure code. The voice travels in `ConversionRequest`, `PendingJob` and the make-on-Mac `request.json`. The Mac publishes `macVoices` (installed, and seconds of work per character when known) beside `macSeen`, and makes a phone's book in the voice it names. A book in a Mac voice is never taken back by the phone: it waits for the Mac. Kokoro on the phone (English Natural without the Mac) is Plan B, not here.

**Tech Stack:** Swift / SwiftUI (iPhone, Mac), AudiobookifyKit, `NSUbiquitousKeyValueStore`, AVFoundation (Listen), Python sidecar.

**Spec:** `docs/superpowers/specs/2026-10-02-voice-choice-design.md` §1, §3 (Mac-there part), §4 (times from the Mac's pace), §5 (Listen). Make-on-Mac: `docs/superpowers/specs/2026-09-30-make-on-mac-design.md`.

## Global Constraints

- Choices `quick | natural | expressive`; Slovak has no Expressive. Old jobs and requests without a voice read as `quick`.
- iPhone first-time default: `quick`. Her pick is remembered per language on this device (`voice.<lang>` in UserDefaults); a pick no longer offered falls back to `quick`.
- Offered on the iPhone: Mac not there → Quick only (the line is hidden); Mac there → Natural, Quick (+ Expressive for English), Natural first.
- A Mac voice shows "Made on your Mac". No model names anywhere (no-jargon test).
- A book in a Mac voice waits for the Mac ("Waiting for your Mac"); the voice never changes mid-book.
- Wording on cards matches the Mac's: "Sounds like a person reading.", "Clear, a little machine-like.", "The most lively reading, and the slowest."
- Repo rules (CLAUDE.md, AGENTS.md): TDD, XcodeGen after `project.yml` edits, iPhone test target does not link the kit, functional iteration, comments only for a non-obvious why.

## Review Focus

1. A Natural book handed over, then the Mac goes away for hours: the phone must keep it waiting, never make it in Quick. Pinned in Task 4 (`testABookInAMacVoiceWaitsForTheMac`).
2. An old `request.json` / `job.json` without `voice`: read as Quick. Pinned in Task 1 and Task 4.
3. Her remembered Natural while the Mac is away: the line is hidden and the book is made in Quick on the phone, her pick kept for next time. Pinned in Task 3 (`testAPickNotOfferedNowIsKeptButNotUsed`).
4. The Mac returns a book in a Mac voice (converter stopped): the phone cannot make it, so it fails plainly instead of making it in Quick. Pinned in Task 4.
5. `macVoices` missing or malformed in the key-value store: no times shown, offers still work. Pinned in Task 1.

---

## Setup

```bash
cd ~/development/tts-app
git worktree add -b feat/iphone-voices --no-track ../tts-app-iphone-voices main
cd ../tts-app-iphone-voices && ln -s ~/development/tts-app/cli/.venv cli/.venv && ln -s ~/development/tts-app/kit/Vendor/espeak-ng.xcframework kit/Vendor/espeak-ng.xcframework
```

### Task 1: Kit — the reading voice, offers, memory and the Mac's voices record

**Files:** Create `kit/Sources/AudiobookifyKit/Voice/ReadingVoice.swift`; modify `HandOff/HandOff.swift` (`HandOffRequest.voice`), `Conversion/Converter.swift` (`ConversionRequest.voice`), `Wording/Wording.swift`, `Playback/Phrasing.swift` (move `workTime`, `readyAround` from the Mac app); test `kit/Tests/AudiobookifyKitTests/ReadingVoiceTests.swift`, `HandOffTests.swift`.

**Produces:**
- `public enum ReadingVoice: String, Codable, CaseIterable, Sendable { case natural, quick, expressive }` with `label`, `blurb`, `isMacOnly` (natural, expressive on the phone in Plan A)
- `public enum VoiceOffers { static func onPhone(language: String, macThere: Bool) -> [ReadingVoice] }`
- `public struct VoiceMemory { init(defaults:); func choice(for language: String, offered: [ReadingVoice]) -> ReadingVoice; func set(_:for:) }` (default `.quick`)
- `public struct MacVoice: Codable, Equatable { installed: Bool; secondsPerCharacter: Double? }`, `public enum MacVoices { static let key = "macVoices"; static func decode(_ data: Data?) -> [String: MacVoice]; static func encode(_:) -> Data; static func key(_ voice: ReadingVoice, _ language: String) -> String }` (`"natural-sk"`)
- `HandOffRequest.voice: String?` (decodes when missing); `ConversionRequest.voice: ReadingVoice = .quick`
- `Wording.voice = "Voice"`, `chooseVoice = "Choose a voice"`, `listen = "Listen"`, `madeOnMac = "Made on your Mac"`, `waitingForMac = "Waiting for your Mac"`, `macCouldNotMake = "Your Mac couldn't make it."`, `macCouldNotMakeSuggestion = "Open the book again to try once more."`, `thisBook(seconds:now:calendar:)`
- `Phrasing.workTime(_:)`, `Phrasing.readyAround(seconds:now:calendar:)` public in the kit (deleted from the Mac app's extension).

- [ ] Write tests: offers (alone → `[.quick]`; Mac there sk → `[.natural, .quick]`; en → `[.natural, .quick, .expressive]`), memory (default quick; kept pick not offered → quick, and `set` keeps it), MacVoices round trip and malformed data → `[:]`, `HandOffRequest` without `voice` decodes with nil, wording in `Wording.all`.
- [ ] Run `cd kit && swift test --filter "ReadingVoiceTests|HandOffTests|WordingTests"` — fails to build.
- [ ] Implement; run again — passes. Run `cd app && ./run-tests.sh` (Phrasing move) — ALL PASSED.
- [ ] Commit `feat(kit): the reading voice she picks, which are offered on the phone, and the Mac's voices`.

### Task 2: Mac — publish its voices, make a phone's book in the voice it names

**Files:** `cli/audiobookify/sidecar.py` (`status` gains `paces`), `cli/tests/test_sidecar.py`; `app/Audiobookify/Models/SidecarEvent.swift` (decode `paces`), `ConversionModel.swift` (`convertFromPhone` uses `request.voice`, publishes macVoices), `Services/MacPresence.swift` (`publish(voices:)`), `app/Tests/main.swift`.

- [ ] Python test: after an estimate measured Natural for `en`, `status` carries `paces: {"natural-en": <seconds per character>}`; before, `paces` is `{}`.
- [ ] Implement `paces` from `timing` (`_PACES` at the current steps).
- [ ] Mac check: `MacVoicesReport.make(status:)` turns the status's offers + paces into `[String: MacVoice]` (installed from `voices`, pace when known). `convertFromPhone` passes `request.voice ?? "quick"` (resolved by the sidecar).
- [ ] `MacPresence` writes `MacVoices.encode(...)` under `MacVoices.key` with every beat, from the latest status.
- [ ] Run Python tests and `./run-tests.sh`; build the Mac app. Commit `feat(mac): the phone learns the Mac's voices, and its books are made in the voice it picked`.

### Task 3: iPhone — the Voice line and sheet

**Files:** `ios/Audiobookify/Sources/BookDraft.swift` (`voice`), `Views/ConfirmView.swift`, create `Views/VoiceSheet.swift`, `Sources/VoiceCards.swift` (pure card lines), `AppModel.swift` (`offeredVoices`, `macVoices`, memory), `project.yml` (bundle `Listen/*.m4a` copied from the Mac app), tests `VoiceCardsTests.swift`, `AppModelVoiceTests.swift`.

- [ ] Tests: `AppModel` offers Quick only with the Mac away (line hidden: `showsVoiceLine == false`), three with the Mac there for English; opening a book picks the remembered voice when offered; `VoiceCards.lines(voice:characters:macVoice:now:)` → blurb, "Made on your Mac" for Mac voices, "This book: about X · ready around Y" when the pace is known, none otherwise; `testAPickNotOfferedNowIsKeptButNotUsed`.
- [ ] Implement; the sheet lists one card per offered voice with Listen (AVAudioPlayer on the bundled sample) and a checkmark on the chosen one; choosing remembers it.
- [ ] Run the iPhone suite. Commit `feat(ios): she picks the voice on the phone, the Mac's voices while it is there`.

### Task 4: iPhone — the voice in the hand-over, and a Mac voice waits for the Mac

**Files:** `Background/PendingJobs.swift` (`voice`), `AppModel.swift` (`make`, `handOver`, `apply`, `restorePending`), `kit/.../Conversion/ConversionQueue.swift` (`.onMac` row text "Waiting for your Mac" when asked), tests `AppModelHandOffTests.swift`, `PendingJobsTests.swift`.

- [ ] Tests: the request carries `voice: "natural"`; `testABookInAMacVoiceWaitsForTheMac` (Mac gone 10 min → no take-back, row says "Waiting for your Mac"); Mac back with a fresh claim → making again; returned.json for a Mac voice → failed with `Wording.macCouldNotMake`; an old job.json without voice restores as Quick.
- [ ] Implement: `make()` hands over when the Mac is there (any voice); a Mac voice with the Mac away cannot be chosen (Task 3), so `make()` never makes a Mac voice on the phone; `apply(.takeBack)` for a Mac voice → `queue.macWaiting(job)` instead.
- [ ] Run kit + iPhone suites. Commit `feat(ios): a book in the Mac's voice is made on the Mac and waits for it`.

### Task 5: Both devices, merge

- [ ] All suites; build both apps from the branch; install; manual: (1) Mac open → Voice line shows three voices for an English book, Natural made on the Mac in Natural; (2) Mac quit → line hidden, Quick on the phone; (3) Natural book, quit the Mac mid-book → "Waiting for your Mac", reopen → carries on.
- [ ] Merge into main (`--no-ff`), regenerate projects, all suites on main, commit.
