# iOS Milestone 0 — On-device voice feasibility — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Prove that the Mac's Piper voice speaks correctly on an iPhone, and find out how fast it runs. This is the gate for the rest of the iOS port.

**Architecture:**
- `kit/` is a new Swift package, `AudiobookifyKit`, for iOS 26 and macOS 14.
- espeak-ng is built from Piper's own pinned commit as a static XCFramework, reached through a small C bridge that mirrors Piper's `espeakbridge.c`.
- Swift turns text into phonemes and phoneme ids exactly as Piper's Python does. This is proven against fixtures exported from the real Python voice.
- onnxruntime runs the same `.onnx` model.
- A throwaway iOS probe app speaks a sentence on the device and reports the realtime factor and peak memory.

**Tech Stack:**
- Swift 6 toolchain (language mode 5), SwiftPM, XcodeGen 2.46.
- espeak-ng `724808c`, CMake 4.x.
- onnxruntime (`microsoft/onnxruntime-swift-package-manager` 1.19.2).
- AVFoundation, pytest, and `piper-tts` 1.7.0 for the reference fixtures.

**Spec:** `docs/superpowers/specs/2026-09-28-ios-port-design.md` — Milestone 0.

## Global Constraints

- Deployment targets: **iOS 26.0**, **macOS 14.0** (kit only).
- Licence stays **GPL-3.0**. espeak-ng is GPL-3.0; onnxruntime is MIT.
- espeak-ng source: `https://github.com/espeak-ng/espeak-ng.git` at **`724808c`**, built with Piper's options: `BUILD_SHARED_LIBS=OFF USE_ASYNC=OFF USE_MBROLA=OFF USE_LIBSONIC=OFF USE_LIBPCAUDIO=OFF USE_KLATT=OFF USE_SPEECHPLAYER=OFF`.
- Voices: `sk_SK-lili-medium`, `en_US-lessac-medium`, read from `~/Library/Application Support/Audiobookify/voices/` on the Mac.
- **espeak-ng dies silently when its data path is longer than 160 bytes.** Keep it at 150 or less, and mirror the data to a short path when it is longer (`CLAUDE.md`).
- Phoneme ids follow Piper exactly: `^`, `_`, then (phoneme, `_`) for each phoneme, then `$`. A phoneme missing from the map is skipped.
- Model inputs: `input` int64 `[1, N]`, `input_lengths` int64 `[1]`, `scales` float32 `[noise_scale, length_scale, noise_w]`. Output: float32 samples.
- Audio is normalised the way Piper does: peak-normalise each sentence (near-silent output becomes silence), then clip to [-1, 1].
- No network at synthesis time.
- **Commits:** only on the branch `feat/ios-m0-voice-feasibility`, created with `--no-track`. Nothing is pushed.

## Review Focus

1. **espeak-ng data path too long inside an iOS app bundle.** The phonemizer must mirror the data to a short path rather than produce silence. → Task 3, `EspeakDataTests`.
2. **Switching between Slovak and English from one call to the next** must not carry over the previous voice. espeak-ng state is global. → Task 3, `testAlternatingVoicesMatchPython`.
3. **Text with no speakable content** (empty, whitespace, punctuation only, emoji) must return no audio without crashing. → Task 3 (phonemes) and Task 5 (`testUnspeakableTextGivesSilenceNotACrash`).
4. **A 900-character sentence**, the longest real one in the sample books, must phonemise completely, with no clause dropped by espeak-ng's buffers. → Task 1 fixture plus Task 3 parity.
5. **A character missing from the voice's phoneme map** must be skipped, not crash. → Task 4, `testUnknownPhonemeIsSkipped`.

## Prerequisites (Marco)

- Decide what to do with the work currently uncommitted on `main`: commit it first, or carry it onto the branch. The branch is created from the current working tree.
- `brew install cmake xcodegen`
- **For Task 7 only:** her iPhone (or yours) on iOS 26, connected by cable. Xcode must be signed in with any Apple ID; a free personal team is enough to run on your own device.

---

### Task 1: Voice reference fixtures from the real Python voice

**Files:**
- Create: `fixtures/voice/sentences.json`
- Create: `fixtures/voice/export_reference.py`
- Create (generated): `fixtures/voice/reference.json`
- Test: `cli/tests/test_voice_fixtures.py`

**Interfaces:**
- Produces: `fixtures/voice/reference.json`, shaped like this:
  `{"piper": "1.7.0", "voices": {"<voice>": {"espeak_voice": str, "cases": [{"name": str, "text": str, "phonemes": [[str]], "ids": [[int]], "samples": [int]}]}}}`.
  There is one inner list per sentence. `samples` holds Piper's sample count for each sentence at `length_scale=1.0`. It is used as a loose duration check only, because Piper adds random noise.

- [ ] **Step 1: Create the branch**

```bash
cd /Users/marcomruz/development/tts-app
git checkout -b feat/ios-m0-voice-feasibility --no-track
```

- [ ] **Step 2: Write the sentences**

`fixtures/voice/sentences.json`:

```json
{
  "sk_SK-lili-medium": [
    {"name": "diacritics", "text": "Ľudia v dedine hovorili o tom celé týždne. Bôľ v jej srdci bol veľký, no vôľa ešte väčšia."},
    {"name": "question", "text": "Kto je tam? Ja som tu!"},
    {"name": "clauses", "text": "Ráno sme vyrazili skoro: cesta viedla popri rieke; vzduch bol chladný, hmla ležala nad lesom."},
    {"name": "no_terminator", "text": "Starý mlyn pri rieke už dávno nemlel"},
    {"name": "long", "text": "Národy slovanské vládnu napospol velikými a drahocennými pokladmi svojej zvláštnej národnej poézie, sú to samorodé, rýdze ako zlato výtvory ducha poetičného, v hojnej miere na tieto národy vyliateho, a obrazotvornosti na krásu a veľkosť bohatej a len týmto národom v istom spôsobe vlastnej, ony záležajú v hrdinských i milostných, smutných i veselých piesňach, bájach a povestiach, každý kmeň a národ v Slovanstve má ich svoje vlastné, staroveké i novšie, staroveké prechoval a prechováva z vekov na veky, z pokolenia na pokolenie skrze ústno podanie, a tie nové vždy ešte tvorí, sem vlastne padajú spevy a piesne prostonárodné, rozličného druhu a spôsobu, ale medzi ostatnými vynikajú jak milostné tak i hrdinské piesne južných Slovanov, maloruské dumy a dumky a tiché milostné piesničky Slovákov."},
    {"name": "punctuation_only", "text": "…"},
    {"name": "emoji", "text": "Dobrý deň 🙂 priateľu."}
  ],
  "en_US-lessac-medium": [
    {"name": "plain", "text": "Alice was beginning to get very tired of sitting by her sister on the bank."},
    {"name": "dialogue", "text": "“Curiouser and curiouser!” cried Alice. Why, she thought, would anyone?"},
    {"name": "no_terminator", "text": "The rain fell heavily against the glass"}
  ]
}
```

- [ ] **Step 3: Write the failing test**

`cli/tests/test_voice_fixtures.py`:

```python
"""The iPhone voice is checked against these. They must be what Piper says."""

import json
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2] / "fixtures" / "voice"
VOICES = Path.home() / "Library" / "Application Support" / "Audiobookify" / "voices"


def load_reference():
    return json.loads((ROOT / "reference.json").read_text(encoding="utf-8"))


def test_every_sentence_has_a_reference():
    sentences = json.loads((ROOT / "sentences.json").read_text(encoding="utf-8"))
    reference = load_reference()["voices"]
    for voice, cases in sentences.items():
        assert [c["name"] for c in reference[voice]["cases"]] == [c["name"] for c in cases]


def test_the_reference_is_what_piper_says_today():
    from piper import PiperVoice

    for voice, entry in load_reference()["voices"].items():
        piper = PiperVoice.load(str(VOICES / f"{voice}.onnx"))
        for case in entry["cases"]:
            phonemes = piper.phonemize(case["text"])
            assert phonemes == case["phonemes"], case["name"]
            assert [piper.phonemes_to_ids(p) for p in phonemes] == case["ids"], case["name"]


def test_the_long_sentence_is_phonemised_to_the_end():
    case = next(c for c in load_reference()["voices"]["sk_SK-lili-medium"]["cases"]
                if c["name"] == "long")
    assert len(case["text"]) > 800
    spoken = "".join("".join(sentence) for sentence in case["phonemes"])
    assert spoken.rstrip().endswith(".")
```

- [ ] **Step 4: Run it to verify it fails**

Run: `cd cli && .venv/bin/python -m pytest tests/test_voice_fixtures.py -q`
Expected: FAIL with `FileNotFoundError: ... reference.json`

- [ ] **Step 5: Write the exporter**

`fixtures/voice/export_reference.py`:

```python
"""Write what the real Piper voice says for every fixture sentence.

    cd cli && .venv/bin/python ../fixtures/voice/export_reference.py
"""

import importlib.metadata
import json
from pathlib import Path

from piper import PiperVoice, SynthesisConfig

HERE = Path(__file__).resolve().parent
VOICES = Path.home() / "Library" / "Application Support" / "Audiobookify" / "voices"


def main() -> None:
    sentences = json.loads((HERE / "sentences.json").read_text(encoding="utf-8"))
    out = {"piper": importlib.metadata.version("piper-tts"), "voices": {}}
    config = SynthesisConfig(length_scale=1.0, normalize_audio=True)

    for voice_name, cases in sentences.items():
        voice = PiperVoice.load(str(VOICES / f"{voice_name}.onnx"))
        entry = {"espeak_voice": voice.config.espeak_voice, "cases": []}
        for case in cases:
            phonemes = voice.phonemize(case["text"])
            entry["cases"].append({
                "name": case["name"],
                "text": case["text"],
                "phonemes": phonemes,
                "ids": [voice.phonemes_to_ids(p) for p in phonemes],
                "samples": [len(chunk.audio_float_array)
                            for chunk in voice.synthesize(case["text"], syn_config=config)],
            })
        out["voices"][voice_name] = entry

    (HERE / "reference.json").write_text(
        json.dumps(out, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
```

- [ ] **Step 6: Generate the reference and run the test**

Run: `cd cli && .venv/bin/python ../fixtures/voice/export_reference.py && .venv/bin/python -m pytest tests/test_voice_fixtures.py -q`
Expected: `3 passed`. Then open `reference.json` and check that `punctuation_only` has `"phonemes": []` or only punctuation, and that `emoji` did not crash.

- [ ] **Step 7: Commit**

```bash
git add fixtures/voice cli/tests/test_voice_fixtures.py
git commit -m "test: Piper voice reference fixtures for the iOS port"
```

---

### Task 2: espeak-ng as an XCFramework, with its data

**Files:**
- Create: `kit/Vendor/build-espeak-ng.sh`
- Create (generated, not committed): `kit/Vendor/espeak-ng.xcframework`, `kit/Sources/AudiobookifyKit/Resources/espeak-ng-data/`
- Modify: `.gitignore` (add `kit/Vendor/espeak-ng.xcframework/`, `kit/Vendor/build/`)

**Interfaces:**
- Produces:
  - `kit/Vendor/espeak-ng.xcframework` with slices `macos-arm64`, `ios-arm64` and `ios-arm64-simulator`. Each slice is a static `libespeak-ng.a` with `libucd.a` merged in, plus `Headers/espeak-ng/speak_lib.h` and `Headers/module.modulemap` declaring module `CEspeakNG`.
  - `Resources/espeak-ng-data/` containing `phondata`, `phonindex`, `phontab`, `intonations`, `sk_dict`, `en_dict`, `lang/`, `voices/`.

- [ ] **Step 1: Write the build script**

`kit/Vendor/build-espeak-ng.sh`:

```bash
#!/bin/bash
# Builds espeak-ng exactly as Piper does (same commit, same options) for the
# Mac, the iPhone and the iPhone simulator, and the data it reads at runtime.
set -euo pipefail
cd "$(dirname "$0")"
COMMIT=724808c
WORK="$PWD/build"
SRC="$WORK/espeak-ng"
OPTS=(-DBUILD_SHARED_LIBS=OFF -DUSE_ASYNC=OFF -DUSE_MBROLA=OFF -DUSE_LIBSONIC=OFF
      -DUSE_LIBPCAUDIO=OFF -DUSE_KLATT=OFF -DUSE_SPEECHPLAYER=OFF -DEXTRA_ru=ON
      -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON)

mkdir -p "$WORK"
[ -d "$SRC" ] || git clone https://github.com/espeak-ng/espeak-ng.git "$SRC"
git -C "$SRC" checkout --quiet "$COMMIT"

build() {  # name, extra cmake args...
  local name=$1; shift
  cmake -S "$SRC" -B "$WORK/$name" "${OPTS[@]}" "$@" \
        -DCMAKE_INSTALL_PREFIX="$WORK/$name/install" \
        "-DCMAKE_C_FLAGS=-D_FILE_OFFSET_BITS=64 -I$SRC/src/ucd-tools/src/include"
  cmake --build "$WORK/$name" --target espeak-ng ucd -j8
  # One library per slice: the ucd tables espeak-ng needs, merged in.
  libtool -static -o "$WORK/$name/libespeak-ng.a" \
    "$(find "$WORK/$name" -name 'libespeak-ng.a' -not -path '*/install/*' | head -1)" \
    "$(find "$WORK/$name" -name 'libucd.a' | head -1)"
}

# The Mac build also compiles the voice data, which is the same on every platform.
build macos -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0
cmake --build "$WORK/macos" -j8
cmake --install "$WORK/macos"
build ios -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_ARCHITECTURES=arm64 \
          -DCMAKE_OSX_DEPLOYMENT_TARGET=26.0 -DCMAKE_OSX_SYSROOT=iphoneos
build sim -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_ARCHITECTURES=arm64 \
          -DCMAKE_OSX_DEPLOYMENT_TARGET=26.0 -DCMAKE_OSX_SYSROOT=iphonesimulator

HEADERS="$WORK/headers"
rm -rf "$HEADERS" && mkdir -p "$HEADERS/espeak-ng"
cp "$SRC/src/include/espeak-ng/speak_lib.h" "$SRC/src/include/espeak-ng/espeak_ng.h" "$HEADERS/espeak-ng/"
cat > "$HEADERS/module.modulemap" <<'MAP'
module CEspeakNG {
    header "espeak-ng/speak_lib.h"
    link "espeak-ng"
    export *
}
MAP

rm -rf espeak-ng.xcframework
xcodebuild -create-xcframework \
  -library "$WORK/macos/libespeak-ng.a" -headers "$HEADERS" \
  -library "$WORK/ios/libespeak-ng.a" -headers "$HEADERS" \
  -library "$WORK/sim/libespeak-ng.a" -headers "$HEADERS" \
  -output espeak-ng.xcframework

# Only the files Slovak and English need. The full set is 20 MB.
DATA_SRC="$WORK/macos/install/share/espeak-ng-data"
DATA="../Sources/AudiobookifyKit/Resources/espeak-ng-data"
rm -rf "$DATA" && mkdir -p "$DATA"
cp "$DATA_SRC"/{phondata,phonindex,phontab,intonations,sk_dict,en_dict} "$DATA/"
cp -R "$DATA_SRC/lang" "$DATA_SRC/voices" "$DATA/"
echo "espeak-ng $COMMIT ready: $(du -sh espeak-ng.xcframework | cut -f1), data $(du -sh "$DATA" | cut -f1)"
```

- [ ] **Step 2: Run it**

Run: `chmod +x kit/Vendor/build-espeak-ng.sh && kit/Vendor/build-espeak-ng.sh`
Expected: the last line reads `espeak-ng 724808c ready: …`.

If the iOS slices fail because the build tries to run a program it just built, which data compilation does: that is expected for `ios` and `sim`. Only the `espeak-ng` and `ucd` targets are built for those slices, never `data`, and the script already does that. Anything else that fails is a real blocker for Milestone 0. Record it in the gate report (Task 7) as "espeak-ng does not build".

- [ ] **Step 3: Verify the slices**

Run:

```bash
cd kit/Vendor
for s in macos-arm64 ios-arm64 ios-arm64-simulator; do
  echo "$s: $(lipo -info espeak-ng.xcframework/$s/libespeak-ng.a | sed 's/.*: //')"
  nm espeak-ng.xcframework/$s/libespeak-ng.a 2>/dev/null | grep -c " T _espeak_TextToPhonemesWithTerminator"
done
```

Expected: each slice is `arm64` and exports `_espeak_TextToPhonemesWithTerminator` (count `1`). `otool -l <slice> | grep -A3 LC_BUILD_VERSION` shows platform `IOS` on the device slice and `IOSSIMULATOR` on the simulator slice.

- [ ] **Step 4: Ignore the build output, and commit the script**

Append to `.gitignore`:

```
kit/Vendor/espeak-ng.xcframework/
kit/Vendor/build/
```

The data folder **is** committed: it is small, and the app needs it at runtime.

```bash
git add kit/Vendor/build-espeak-ng.sh .gitignore kit/Sources/AudiobookifyKit/Resources/espeak-ng-data
git commit -m "build: espeak-ng for iPhone and Mac, same commit and options as Piper"
```

---

### Task 3: Phonemes in Swift, matching Piper exactly

**Files:**
- Create: `kit/Package.swift`
- Create: `kit/Sources/CEspeakBridge/include/espeak_bridge.h`
- Create: `kit/Sources/CEspeakBridge/espeak_bridge.c`
- Create: `kit/Sources/AudiobookifyKit/Voice/EspeakData.swift`
- Create: `kit/Sources/AudiobookifyKit/Voice/Phonemizer.swift`
- Test: `kit/Tests/AudiobookifyKitTests/VoiceReference.swift`
- Test: `kit/Tests/AudiobookifyKitTests/EspeakDataTests.swift`
- Test: `kit/Tests/AudiobookifyKitTests/PhonemizerTests.swift`

**Interfaces:**
- Consumes: `espeak-ng.xcframework` and `Resources/espeak-ng-data` from Task 2; `fixtures/voice/reference.json` from Task 1.
- Produces:
  - `enum EspeakData { static func resolve(bundled: URL, shortRoot: URL) throws -> URL; static let maxPathBytes = 150 }`
  - `actor Phonemizer { init(dataDirectory: URL) throws; func phonemize(_ text: String, voice: String) throws -> [[String]]; static var bundledData: URL }`
  - `enum PhonemizerError: Error { case initialiseFailed, voiceNotFound(String) }`
  - Test helper: `VoiceReference.load() -> VoiceReference` with `.voices[name].cases[i].{name,text,phonemes,ids,samples}`.

- [ ] **Step 1: Create the package**

`kit/Package.swift`:

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AudiobookifyKit",
    platforms: [.iOS("26.0"), .macOS(.v14)],
    products: [.library(name: "AudiobookifyKit", targets: ["AudiobookifyKit"])],
    dependencies: [
        .package(url: "https://github.com/microsoft/onnxruntime-swift-package-manager",
                 exact: "1.19.2"),
    ],
    targets: [
        .binaryTarget(name: "CEspeakNG", path: "Vendor/espeak-ng.xcframework"),
        .target(name: "CEspeakBridge", dependencies: ["CEspeakNG"]),
        .target(
            name: "AudiobookifyKit",
            dependencies: [
                "CEspeakBridge",
                .product(name: "onnxruntime", package: "onnxruntime-swift-package-manager"),
            ],
            resources: [.copy("Resources/espeak-ng-data")],
            swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(
            name: "AudiobookifyKitTests",
            dependencies: ["AudiobookifyKit"],
            swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
```

- [ ] **Step 2: Write the C bridge**

It mirrors `piper1-gpl/src/piper/espeakbridge.c` clause for clause, so the terminator mapping cannot drift.

`kit/Sources/CEspeakBridge/include/espeak_bridge.h`:

```c
#ifndef ESPEAK_BRIDGE_H
#define ESPEAK_BRIDGE_H

/// 0 on success.
int abk_initialize(const char *data_dir);
/// 0 on success.
int abk_set_voice(const char *voice);
/// Phonemes (IPA) for the next clause of *text, advancing *text; NULL at the end.
/// terminator gets one of ".?!,:;" or 0; end_of_sentence gets 1 or 0.
const char *abk_next_clause(const char **text, char *terminator, int *end_of_sentence);

#endif
```

`kit/Sources/CEspeakBridge/espeak_bridge.c`:

```c
#include "espeak_bridge.h"
#include <espeak-ng/speak_lib.h>

#define CLAUSE_INTONATION_FULL_STOP 0x00000000
#define CLAUSE_INTONATION_COMMA 0x00001000
#define CLAUSE_INTONATION_QUESTION 0x00002000
#define CLAUSE_INTONATION_EXCLAMATION 0x00003000
#define CLAUSE_TYPE_CLAUSE 0x00040000
#define CLAUSE_TYPE_SENTENCE 0x00080000
#define CLAUSE_PERIOD (40 | CLAUSE_INTONATION_FULL_STOP | CLAUSE_TYPE_SENTENCE)
#define CLAUSE_COMMA (20 | CLAUSE_INTONATION_COMMA | CLAUSE_TYPE_CLAUSE)
#define CLAUSE_QUESTION (40 | CLAUSE_INTONATION_QUESTION | CLAUSE_TYPE_SENTENCE)
#define CLAUSE_EXCLAMATION (45 | CLAUSE_INTONATION_EXCLAMATION | CLAUSE_TYPE_SENTENCE)
#define CLAUSE_COLON (30 | CLAUSE_INTONATION_FULL_STOP | CLAUSE_TYPE_CLAUSE)
#define CLAUSE_SEMICOLON (30 | CLAUSE_INTONATION_COMMA | CLAUSE_TYPE_CLAUSE)

int abk_initialize(const char *data_dir) {
    return espeak_Initialize(AUDIO_OUTPUT_SYNCHRONOUS, 0, data_dir, 0) < 0 ? -1 : 0;
}

int abk_set_voice(const char *voice) {
    return espeak_SetVoiceByName(voice) == EE_OK ? 0 : -1;
}

const char *abk_next_clause(const char **text, char *terminator, int *end_of_sentence) {
    if (*text == NULL) return NULL;
    int clause = 0;
    const char *phonemes = espeak_TextToPhonemesWithTerminator(
        (const void **)text, espeakCHARS_AUTO, espeakPHONEMES_IPA, &clause);
    clause &= 0x000FFFFF;
    switch (clause) {
        case CLAUSE_PERIOD: *terminator = '.'; break;
        case CLAUSE_QUESTION: *terminator = '?'; break;
        case CLAUSE_EXCLAMATION: *terminator = '!'; break;
        case CLAUSE_COMMA: *terminator = ','; break;
        case CLAUSE_COLON: *terminator = ':'; break;
        case CLAUSE_SEMICOLON: *terminator = ';'; break;
        default: *terminator = 0;
    }
    *end_of_sentence = (clause & CLAUSE_TYPE_SENTENCE) == CLAUSE_TYPE_SENTENCE;
    return phonemes;
}
```

- [ ] **Step 3: Write the fixture loader and the failing tests**

`kit/Tests/AudiobookifyKitTests/VoiceReference.swift`:

```swift
import Foundation

/// What the real Piper voice says for each fixture sentence (fixtures/voice).
struct VoiceReference: Decodable {
    struct Case: Decodable { let name, text: String; let phonemes: [[String]]; let ids: [[Int]]; let samples: [Int] }
    struct Voice: Decodable {
        let espeakVoice: String
        let cases: [Case]
        enum CodingKeys: String, CodingKey { case espeakVoice = "espeak_voice", cases }
    }
    let voices: [String: Voice]

    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    static func load() -> VoiceReference {
        let url = root.appendingPathComponent("fixtures/voice/reference.json")
        return try! JSONDecoder().decode(VoiceReference.self, from: Data(contentsOf: url))
    }

    static var voicesDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Audiobookify/voices")
    }
}
```

`kit/Tests/AudiobookifyKitTests/EspeakDataTests.swift`:

```swift
import XCTest
@testable import AudiobookifyKit

final class EspeakDataTests: XCTestCase {
    func testAShortPathIsUsedAsItIs() throws {
        let bundled = URL(fileURLWithPath: "/tmp/abk/espeak-ng-data")
        XCTAssertEqual(try EspeakData.resolve(bundled: bundled, shortRoot: URL(fileURLWithPath: "/tmp/x")), bundled)
    }

    func testALongBundlePathIsMirroredToAShortOne() throws {
        let fm = FileManager.default
        let deep = fm.temporaryDirectory
            .appendingPathComponent(String(repeating: "very-long-folder-name/", count: 8))
            .appendingPathComponent("espeak-ng-data")
        try fm.createDirectory(at: deep, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: deep.appendingPathComponent("phontab"))
        let short = fm.temporaryDirectory.appendingPathComponent("abk-\(UUID().uuidString.prefix(6))")

        let resolved = try EspeakData.resolve(bundled: deep, shortRoot: short)

        XCTAssertLessThanOrEqual(resolved.path.utf8.count, EspeakData.maxPathBytes)
        XCTAssertTrue(fm.fileExists(atPath: resolved.appendingPathComponent("phontab").path))
    }
}
```

`kit/Tests/AudiobookifyKitTests/PhonemizerTests.swift`:

```swift
import XCTest
@testable import AudiobookifyKit

final class PhonemizerTests: XCTestCase {
    private func makePhonemizer() throws -> Phonemizer {
        try Phonemizer(dataDirectory: Phonemizer.bundledData)
    }

    func testEverySentenceMatchesPython() async throws {
        let phonemizer = try makePhonemizer()
        for (_, voice) in VoiceReference.load().voices {
            for c in voice.cases {
                let got = try await phonemizer.phonemize(c.text, voice: voice.espeakVoice)
                XCTAssertEqual(got, c.phonemes, "\(voice.espeakVoice)/\(c.name)")
            }
        }
    }

    func testAlternatingVoicesMatchPython() async throws {
        let phonemizer = try makePhonemizer()
        let ref = VoiceReference.load()
        let sk = ref.voices["sk_SK-lili-medium"]!, en = ref.voices["en_US-lessac-medium"]!
        for (a, b) in zip(sk.cases, en.cases) {
            let gotSk = try await phonemizer.phonemize(a.text, voice: sk.espeakVoice)
            let gotEn = try await phonemizer.phonemize(b.text, voice: en.espeakVoice)
            XCTAssertEqual(gotSk, a.phonemes, "sk/\(a.name) after English")
            XCTAssertEqual(gotEn, b.phonemes, "en/\(b.name) after Slovak")
        }
    }

    func testEmptyTextHasNoPhonemes() async throws {
        let phonemizer = try makePhonemizer()
        let empty = try await phonemizer.phonemize("", voice: "sk")
        let spaces = try await phonemizer.phonemize("   \n ", voice: "sk")
        XCTAssertEqual(empty, [])
        XCTAssertEqual(spaces, [])
    }

    func testAnUnknownVoiceIsAPlainError() async throws {
        let phonemizer = try makePhonemizer()
        do {
            _ = try await phonemizer.phonemize("x", voice: "no-such-voice")
            XCTFail("expected an error")
        } catch PhonemizerError.voiceNotFound(let name) {
            XCTAssertEqual(name, "no-such-voice")
        }
    }
}
```

- [ ] **Step 4: Run them to verify they fail**

Run: `cd kit && swift build 2>&1 | tail -3; swift test 2>&1 | tail -5`
Expected: a compile failure with `cannot find 'EspeakData' in scope` / `cannot find 'Phonemizer' in scope`. The package itself, including the xcframework and onnxruntime, must resolve. If `swift package resolve` fails on onnxruntime, stop and report it.

- [ ] **Step 5: Implement `EspeakData`**

`kit/Sources/AudiobookifyKit/Voice/EspeakData.swift`:

```swift
import Foundation

/// Where espeak-ng reads its data from.
///
/// espeak-ng keeps its data path in a fixed 160-byte buffer. Given a longer
/// one, it falls back to a path compiled in on someone else's machine and
/// produces no sound at all, without an error. An app's bundle path on an
/// iPhone is long enough to hit this, so a long path is mirrored somewhere
/// short first.
enum EspeakData {
    static let maxPathBytes = 150

    static func resolve(bundled: URL, shortRoot: URL) throws -> URL {
        guard bundled.path.utf8.count > maxPathBytes else { return bundled }
        let target = shortRoot.appendingPathComponent("espeak-ng-data")
        let fm = FileManager.default
        if fm.fileExists(atPath: target.appendingPathComponent("phontab").path) { return target }
        try? fm.removeItem(at: target)
        try fm.createDirectory(at: shortRoot, withIntermediateDirectories: true)
        try fm.copyItem(at: bundled, to: target)
        return target
    }
}
```

- [ ] **Step 6: Implement `Phonemizer`**

`kit/Sources/AudiobookifyKit/Voice/Phonemizer.swift`:

```swift
import CEspeakBridge
import Foundation

enum PhonemizerError: Error { case initialiseFailed, voiceNotFound(String) }

/// Text to phonemes, sentence by sentence, exactly as Piper's Python does it
/// (piper/phonemize_espeak.py). An actor because espeak-ng's state is global:
/// one voice at a time, one call at a time.
actor Phonemizer {
    private static let languageSwitch = try! NSRegularExpression(pattern: #"\([^)]+\)"#)

    init(dataDirectory: URL) throws {
        let short = FileManager.default.temporaryDirectory.appendingPathComponent("abk")
        let data = try EspeakData.resolve(bundled: dataDirectory, shortRoot: short)
        // espeak-ng wants the folder that contains `espeak-ng-data`.
        guard abk_initialize(data.deletingLastPathComponent().path) == 0 else {
            throw PhonemizerError.initialiseFailed
        }
    }

    func phonemize(_ text: String, voice: String) throws -> [[String]] {
        guard abk_set_voice(voice) == 0 else { throw PhonemizerError.voiceNotFound(voice) }

        var sentences: [[String]] = []
        var sentence: [String] = []
        text.withCString { start in
            var cursor: UnsafePointer<CChar>? = start
            var terminator: CChar = 0
            var endOfSentence: Int32 = 0
            while let clause = abk_next_clause(&cursor, &terminator, &endOfSentence) {
                var phonemes = String(cString: clause)
                phonemes = Self.languageSwitch.stringByReplacingMatches(
                    in: phonemes, range: NSRange(phonemes.startIndex..., in: phonemes),
                    withTemplate: "")
                if terminator != 0 {
                    let mark = String(UnicodeScalar(UInt8(bitPattern: terminator)))
                    phonemes += mark
                    // A comma, colon or semicolon is not a sentence boundary.
                    if [",", ":", ";"].contains(mark) { phonemes += " " }
                }
                // Python's list(NFD(s)) splits into code points, accents included.
                sentence += phonemes.decomposedStringWithCanonicalMapping
                    .unicodeScalars.map { String($0) }
                if endOfSentence != 0 {
                    sentences.append(sentence)
                    sentence = []
                }
            }
        }
        if !sentence.isEmpty { sentences.append(sentence) }
        // Piper drops a trailing empty sentence.
        if sentences.last?.isEmpty == true { sentences.removeLast() }
        return sentences
    }
}

extension Phonemizer {
    /// The espeak-ng data that ships inside the kit.
    static var bundledData: URL {
        Bundle.module.url(forResource: "espeak-ng-data", withExtension: nil)!
    }
}
```

- [ ] **Step 7: Run the tests**

Run: `cd kit && swift test 2>&1 | tail -8`
Expected: all `EspeakDataTests` and `PhonemizerTests` pass.

If a case fails, the assertion shows which sentence. Compare it with the Python output character by character, using `python3 -c "print([hex(ord(c)) for c in ...])"`. A mismatch is a real bug in the port. Never loosen the assertion.

- [ ] **Step 8: Commit**

```bash
git add kit/Package.swift kit/Sources/CEspeakBridge kit/Sources/AudiobookifyKit/Voice kit/Tests
git commit -m "feat(kit): phonemes in Swift, matching Piper sentence for sentence"
```

---

### Task 4: Voice config and phoneme ids

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Voice/VoiceConfig.swift`
- Create: `kit/Sources/AudiobookifyKit/Voice/PhonemeIDs.swift`
- Test: `kit/Tests/AudiobookifyKitTests/PhonemeIDsTests.swift`

**Interfaces:**
- Consumes: `Phonemizer.phonemize` (Task 3), `VoiceReference` (Task 3 tests).
- Produces:
  - `struct VoiceConfig: Decodable { let sampleRate: Int; let espeakVoice: String; let noiseScale: Float; let lengthScale: Float; let noiseW: Float; let phonemeIDMap: [String: [Int]]; static func load(_ url: URL) throws -> VoiceConfig }`
  - `enum PhonemeIDs { static func ids(for phonemes: [String], map: [String: [Int]]) -> [Int] }`

- [ ] **Step 1: Write the failing tests**

`kit/Tests/AudiobookifyKitTests/PhonemeIDsTests.swift`:

```swift
import XCTest
@testable import AudiobookifyKit

final class PhonemeIDsTests: XCTestCase {
    private func config(_ name: String) throws -> VoiceConfig {
        try VoiceConfig.load(VoiceReference.voicesDirectory.appendingPathComponent("\(name).onnx.json"))
    }

    func testTheVoiceConfigIsRead() throws {
        let sk = try config("sk_SK-lili-medium")
        XCTAssertEqual(sk.sampleRate, 22050)
        XCTAssertEqual(sk.espeakVoice, "sk")
        XCTAssertEqual(sk.noiseScale, 0.667, accuracy: 0.0001)
        XCTAssertEqual(sk.noiseW, 0.8, accuracy: 0.0001)
        XCTAssertEqual(sk.phonemeIDMap["^"], [1])
    }

    func testIdsMatchPythonForEverySentence() throws {
        for (name, voice) in VoiceReference.load().voices {
            let map = try config(name).phonemeIDMap
            for c in voice.cases {
                XCTAssertEqual(c.phonemes.map { PhonemeIDs.ids(for: $0, map: map) }, c.ids,
                               "\(name)/\(c.name)")
            }
        }
    }

    func testUnknownPhonemeIsSkipped() {
        let map = ["^": [1], "$": [2], "_": [0], "a": [14]]
        XCTAssertEqual(PhonemeIDs.ids(for: ["a", "🙂", "a"], map: map), [1, 0, 14, 0, 14, 0, 2])
    }
}
```

- [ ] **Step 2: Run them to verify they fail**

Run: `cd kit && swift test --filter PhonemeIDsTests 2>&1 | tail -3`
Expected: compile failure with `cannot find 'VoiceConfig' in scope`.

- [ ] **Step 3: Implement**

`kit/Sources/AudiobookifyKit/Voice/VoiceConfig.swift`:

```swift
import Foundation

/// The `.onnx.json` that sits beside every Piper voice.
struct VoiceConfig: Decodable {
    let sampleRate: Int
    let espeakVoice: String
    let noiseScale: Float
    let lengthScale: Float
    let noiseW: Float
    let phonemeIDMap: [String: [Int]]

    private struct Raw: Decodable {
        struct Audio: Decodable { let sample_rate: Int }
        struct Espeak: Decodable { let voice: String }
        struct Inference: Decodable { let noise_scale: Float; let length_scale: Float; let noise_w: Float }
        let audio: Audio; let espeak: Espeak; let inference: Inference
        let phoneme_id_map: [String: [Int]]
    }

    init(from decoder: Decoder) throws {
        let raw = try Raw(from: decoder)
        sampleRate = raw.audio.sample_rate
        espeakVoice = raw.espeak.voice
        noiseScale = raw.inference.noise_scale
        lengthScale = raw.inference.length_scale
        noiseW = raw.inference.noise_w
        phonemeIDMap = raw.phoneme_id_map
    }

    static func load(_ url: URL) throws -> VoiceConfig {
        try JSONDecoder().decode(VoiceConfig.self, from: Data(contentsOf: url))
    }
}
```

`kit/Sources/AudiobookifyKit/Voice/PhonemeIDs.swift`:

```swift
/// Phonemes to model input, as piper/phoneme_ids.py does it: start, pad, then
/// each phoneme followed by a pad, then end. A phoneme the voice does not know
/// is skipped, as Piper skips it.
enum PhonemeIDs {
    static func ids(for phonemes: [String], map: [String: [Int]]) -> [Int] {
        let pad = map["_"] ?? []
        let body = phonemes.compactMap { map[$0] }.flatMap { $0 + pad }
        return (map["^"] ?? []) + pad + body + (map["$"] ?? [])
    }
}
```

- [ ] **Step 4: Run the tests**

Run: `cd kit && swift test --filter PhonemeIDsTests 2>&1 | tail -3`
Expected: `3 tests passed`.

- [ ] **Step 5: Commit**

```bash
git add kit/Sources/AudiobookifyKit/Voice/VoiceConfig.swift kit/Sources/AudiobookifyKit/Voice/PhonemeIDs.swift kit/Tests/AudiobookifyKitTests/PhonemeIDsTests.swift
git commit -m "feat(kit): voice config and phoneme ids, matching Piper"
```

---

### Task 5: The Piper model through onnxruntime

**Files:**
- Create: `kit/Sources/AudiobookifyKit/Voice/PiperModel.swift`
- Create: `kit/Sources/AudiobookifyKit/Voice/Speaker.swift`
- Test: `kit/Tests/AudiobookifyKitTests/SpeakerTests.swift`

**Interfaces:**
- Consumes: `Phonemizer`, `VoiceConfig`, `PhonemeIDs`.
- Produces:
  - `final class PiperModel { init(modelURL: URL, config: VoiceConfig, threads: Int) throws; func samples(ids: [Int], lengthScale: Float) throws -> [Float] }`
  - `final class Speaker { let sampleRate: Int; init(modelURL: URL, phonemizer: Phonemizer, threads: Int = 2) async throws; func say(_ text: String, lengthScale: Float = 1.0) async throws -> [Float] }`

- [ ] **Step 1: Write the failing tests**

`kit/Tests/AudiobookifyKitTests/SpeakerTests.swift`:

```swift
import XCTest
@testable import AudiobookifyKit

final class SpeakerTests: XCTestCase {
    private func speaker(_ name: String) async throws -> Speaker {
        let phonemizer = try Phonemizer(dataDirectory: Phonemizer.bundledData)
        return try await Speaker(
            modelURL: VoiceReference.voicesDirectory.appendingPathComponent("\(name).onnx"),
            phonemizer: phonemizer)
    }

    func testASlovakSentenceIsSpokenAtAboutPipersLength() async throws {
        let reference = VoiceReference.load().voices["sk_SK-lili-medium"]!.cases
            .first { $0.name == "diacritics" }!
        let s = try await speaker("sk_SK-lili-medium")
        let audio = try await s.say(reference.text)

        let expected = Double(reference.samples.reduce(0, +))
        // Piper adds random noise to durations, so this is a loose check that
        // the model is being fed the right thing, not an exact match.
        XCTAssertEqual(Double(audio.count), expected, accuracy: expected * 0.15)
        XCTAssertGreaterThan(audio.map(abs).max() ?? 0, 0.5, "peak-normalised speech")
        XCTAssertLessThanOrEqual(audio.map(abs).max() ?? 0, 1.0)
    }

    func testSlowerReadingIsLonger() async throws {
        let s = try await speaker("sk_SK-lili-medium")
        let normal = try await s.say("Starý mlyn pri rieke už dávno nemlel.", lengthScale: 1.0)
        let slower = try await s.say("Starý mlyn pri rieke už dávno nemlel.", lengthScale: 1.3)
        XCTAssertGreaterThan(slower.count, normal.count)
    }

    func testUnspeakableTextGivesSilenceNotACrash() async throws {
        let s = try await speaker("sk_SK-lili-medium")
        let blank = try await s.say("   ")
        XCTAssertEqual(blank.count, 0)
        let emojiOnly = try await s.say("🙂")
        XCTAssertLessThanOrEqual(emojiOnly.map(abs).max() ?? 0, 1.0)
    }

    func testEnglishSpeaksToo() async throws {
        let s = try await speaker("en_US-lessac-medium")
        XCTAssertEqual(s.sampleRate, 22050)
        let audio = try await s.say("The rain fell.")
        XCTAssertGreaterThan(audio.count, 5000)
    }
}
```

- [ ] **Step 2: Run them to verify they fail**

Run: `cd kit && swift test --filter SpeakerTests 2>&1 | tail -3`
Expected: compile failure with `cannot find 'Speaker' in scope`.

- [ ] **Step 3: Implement `PiperModel`**

`kit/Sources/AudiobookifyKit/Voice/PiperModel.swift`:

```swift
import Foundation
import OnnxRuntimeBindings

/// One Piper voice model, run with onnxruntime exactly as piper/voice.py runs it.
final class PiperModel {
    private let env: ORTEnv
    private let session: ORTSession
    private let config: VoiceConfig

    init(modelURL: URL, config: VoiceConfig, threads: Int) throws {
        self.config = config
        env = try ORTEnv(loggingLevel: .warning)
        let options = try ORTSessionOptions()
        try options.setIntraOpNumThreads(Int32(threads))
        session = try ORTSession(env: env, modelPath: modelURL.path, sessionOptions: options)
    }

    /// Raw samples for one sentence's ids, before normalising.
    func samples(ids: [Int], lengthScale: Float) throws -> [Float] {
        var input = ids.map(Int64.init)
        var lengths = [Int64(ids.count)]
        var scales: [Float] = [config.noiseScale, lengthScale, config.noiseW]

        let inputs: [String: ORTValue] = [
            "input": try tensor(&input, .int64, shape: [1, ids.count]),
            "input_lengths": try tensor(&lengths, .int64, shape: [1]),
            "scales": try tensor(&scales, .float, shape: [3]),
        ]
        let outputs = try session.run(withInputs: inputs, outputNames: ["output"], runOptions: nil)
        guard let output = outputs["output"] else { return [] }
        let data = try output.tensorData() as Data
        return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }

    private func tensor<T>(_ values: inout [T], _ type: ORTTensorElementDataType,
                           shape: [Int]) throws -> ORTValue {
        let data = values.withUnsafeMutableBytes { NSMutableData(bytes: $0.baseAddress!, length: $0.count) }
        return try ORTValue(tensorData: data, elementType: type, shape: shape.map { NSNumber(value: $0) })
    }
}
```

- [ ] **Step 4: Implement `Speaker`**

`kit/Sources/AudiobookifyKit/Voice/Speaker.swift`:

```swift
import Foundation

/// Text in, samples out: phonemes, then ids, then the model, for each sentence.
final class Speaker {
    let sampleRate: Int
    private let model: PiperModel
    private let config: VoiceConfig
    private let phonemizer: Phonemizer

    init(modelURL: URL, phonemizer: Phonemizer, threads: Int = 2) async throws {
        config = try VoiceConfig.load(URL(fileURLWithPath: modelURL.path + ".json"))
        model = try PiperModel(modelURL: modelURL, config: config, threads: threads)
        sampleRate = config.sampleRate
        self.phonemizer = phonemizer
    }

    func say(_ text: String, lengthScale: Float = 1.0) async throws -> [Float] {
        let sentences = try await phonemizer.phonemize(text, voice: config.espeakVoice)
        return try sentences.filter { !$0.isEmpty }.flatMap { phonemes in
            let raw = try model.samples(ids: PhonemeIDs.ids(for: phonemes, map: config.phonemeIDMap),
                                        lengthScale: lengthScale)
            return Self.normalised(raw)
        }
    }

    /// As Piper does with normalize_audio: scale to the loudest sample, silence
    /// if there is nothing there, then clip.
    static func normalised(_ samples: [Float]) -> [Float] {
        let peak = samples.map(abs).max() ?? 0
        guard peak >= 1e-8 else { return [Float](repeating: 0, count: samples.count) }
        return samples.map { min(max($0 / peak, -1), 1) }
    }
}
```

- [ ] **Step 5: Run the tests**

Run: `cd kit && swift test 2>&1 | tail -8`
Expected: every test in the package passes.

If `import OnnxRuntimeBindings` fails, run `swift package show-dependencies` and `ls .build/checkouts/onnxruntime-swift-package-manager/`, then read the package's `Package.swift` for the Swift module name that the `onnxruntime` product exports. Use that name. The API calls above follow its Objective-C interface (`ORTEnv`, `ORTSession`, `ORTValue`).

- [ ] **Step 6: Commit**

```bash
git add kit/Sources/AudiobookifyKit/Voice/PiperModel.swift kit/Sources/AudiobookifyKit/Voice/Speaker.swift kit/Tests/AudiobookifyKitTests/SpeakerTests.swift
git commit -m "feat(kit): Piper voice through onnxruntime"
```

---

### Task 6: iPhone probe app

**Files:**
- Create: `ios/VoiceProbe/project.yml`
- Create: `ios/VoiceProbe/Sources/VoiceProbeApp.swift`
- Create: `ios/VoiceProbe/Sources/ProbeModel.swift`
- Create: `ios/VoiceProbe/copy-voice.sh`
- Modify: `kit/Sources/AudiobookifyKit/Voice/Speaker.swift` and `Phonemizer.swift` (make `Speaker`, `Phonemizer`, their initialisers and `say`/`phonemize` `public`)
- Modify: `.gitignore` (add `ios/VoiceProbe/Voice/`, `ios/VoiceProbe/*.xcodeproj/`)

**Interfaces:**
- Consumes: `Speaker`, `Phonemizer` (Task 5), now `public`.
- Produces: `ProbeModel.measure() async -> ProbeResult` with `realtimeFactor: Double`, `peakMemoryMB: Double`, `audioSeconds: Double` and `loadSeconds: Double`, displayed on screen.

This app is throwaway. It exists to answer the gate question, and is deleted once Milestone 3 has the real app.

- [ ] **Step 1: Make the voice types public**

In `Phonemizer.swift`, change `actor Phonemizer` to `public actor Phonemizer`, `init(dataDirectory:)` to `public init(dataDirectory:)`, and `func phonemize` to `public func phonemize`, and `static var bundledData` to `public static var bundledData`. In `Speaker.swift`, change `final class Speaker` to `public final class Speaker`, `let sampleRate` to `public let sampleRate`, `init(modelURL:…)` to `public init(modelURL:…)`, and `func say` to `public func say`. The voice is heard for the first time in this task, in the simulator (Step 5).

Run: `cd kit && swift test 2>&1 | tail -2`
Expected: all pass.

- [ ] **Step 2: The project**

`ios/VoiceProbe/project.yml`:

```yaml
name: VoiceProbe
options:
  deploymentTarget: { iOS: "26.0" }
packages:
  AudiobookifyKit: { path: ../../kit }
targets:
  VoiceProbe:
    type: application
    platform: iOS
    sources: [Sources]
    resources: [Voice]
    dependencies: [{ package: AudiobookifyKit }]
    settings:
      PRODUCT_BUNDLE_IDENTIFIER: com.marcomruz.audiobookify.voiceprobe
      SWIFT_VERSION: "5.0"
      INFOPLIST_KEY_UILaunchScreen_Generation: YES
      GENERATE_INFOPLIST_FILE: YES
      CODE_SIGN_STYLE: Automatic
```

`ios/VoiceProbe/copy-voice.sh` (the probe bundles the voice so it needs no download code yet):

```bash
#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p Voice
cp "$HOME/Library/Application Support/Audiobookify/voices/sk_SK-lili-medium.onnx"* Voice/
```

- [ ] **Step 3: The measurement**

`ios/VoiceProbe/Sources/ProbeModel.swift`:

```swift
import AudiobookifyKit
import AVFoundation
import Darwin
import Observation

struct ProbeResult {
    let loadSeconds, audioSeconds, synthSeconds, peakMemoryMB: Double
    var realtimeFactor: Double { synthSeconds > 0 ? audioSeconds / synthSeconds : 0 }
}

@MainActor @Observable
final class ProbeModel {
    var result: ProbeResult?
    var status = "Ready"
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()

    /// A real paragraph from the sample book: long enough to time honestly.
    static let text = """
    Ráno sme vyrazili skoro, ešte pred svitaním. Cesta viedla popri rieke a vzduch \
    bol chladný. Na kopcoch ležala hmla, ktorá sa pomaly dvíhala nad lesom. Zastavili \
    sme sa v malej dedine, kde nás privítali veľmi srdečne. Ľudia tam hovorili pomaly \
    a s úsmevom. Kúpili sme si chlieb a syr na trhu.
    """

    func measure() async {
        status = "Loading the voice"
        do {
            let started = Date()
            let model = Bundle.main.url(forResource: "sk_SK-lili-medium", withExtension: "onnx")!
            let speaker = try await Speaker(modelURL: model,
                                            phonemizer: try Phonemizer(dataDirectory: Phonemizer.bundledData))
            let loaded = Date().timeIntervalSince(started)

            status = "Speaking"
            let synthStart = Date()
            let samples = try await speaker.say(Self.text)
            let synth = Date().timeIntervalSince(synthStart)

            result = ProbeResult(loadSeconds: loaded,
                                 audioSeconds: Double(samples.count) / Double(speaker.sampleRate),
                                 synthSeconds: synth, peakMemoryMB: Self.footprintMB())
            status = "Done"
            try play(samples, rate: speaker.sampleRate)
        } catch {
            status = "Failed: \(error)"
        }
    }

    private func play(_ samples: [Float], rate: Int) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: Double(rate), channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        buffer.frameLength = buffer.frameCapacity
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        try AVAudioSession.sharedInstance().setCategory(.playback)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        try engine.start()
        node.scheduleBuffer(buffer)
        node.play()
    }

    /// What iOS counts against the app's memory limit.
    private static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }
}
```

`ios/VoiceProbe/Sources/VoiceProbeApp.swift`:

```swift
import SwiftUI

@main
struct VoiceProbeApp: App {
    @State private var probe = ProbeModel()

    var body: some Scene {
        WindowGroup {
            VStack(spacing: 20) {
                Text("Voice probe").font(.title2.weight(.semibold))
                Button("Speak a Slovak paragraph") { Task { await probe.measure() } }
                    .buttonStyle(.borderedProminent)
                Text(probe.status).foregroundStyle(.secondary)
                if let r = probe.result {
                    Grid(alignment: .leading) {
                        GridRow { Text("Realtime factor"); Text(String(format: "%.1f×", r.realtimeFactor)).bold() }
                        GridRow { Text("Audio"); Text(String(format: "%.1f s", r.audioSeconds)) }
                        GridRow { Text("Synthesis"); Text(String(format: "%.1f s", r.synthSeconds)) }
                        GridRow { Text("Voice load"); Text(String(format: "%.1f s", r.loadSeconds)) }
                        GridRow { Text("Memory"); Text(String(format: "%.0f MB", r.peakMemoryMB)) }
                    }
                    .font(.body.monospacedDigit())
                }
            }
            .padding()
        }
    }
}
```

- [ ] **Step 4: Build for the simulator**

```bash
printf 'ios/VoiceProbe/Voice/\nios/VoiceProbe/*.xcodeproj/\n' >> .gitignore
cd ios/VoiceProbe && chmod +x copy-voice.sh && ./copy-voice.sh && xcodegen generate
xcodebuild -project VoiceProbe.xcodeproj -scheme VoiceProbe \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build build 2>&1 | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 5: Run in the simulator**

```bash
xcrun simctl boot "iPhone 17" 2>/dev/null || true
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/VoiceProbe.app
xcrun simctl launch --console-pty booted com.marcomruz.audiobookify.voiceprobe
```

Ask Marco to press the button in the Simulator window, confirm the Slovak paragraph is heard, and read out the numbers. The simulator's realtime factor is **not** the gate number (it runs on the Mac's CPU). It only proves the app works end to end.

- [ ] **Step 6: Commit**

```bash
git add ios/VoiceProbe/project.yml ios/VoiceProbe/Sources ios/VoiceProbe/copy-voice.sh .gitignore kit/Sources/AudiobookifyKit/Voice
git commit -m "feat(ios): voice probe app for the on-device feasibility gate"
```

---

### Task 7: On-device measurement and the gate report

**Files:**
- Create: `docs/superpowers/specs/2026-09-28-ios-m0-results.md`

**Interfaces:**
- Consumes: the probe app from Task 6, running on a real iPhone.
- Produces: the go / re-plan decision that the Milestone 1 plan starts from.

- [ ] **Step 1: Marco runs it on the iPhone**

Marco does these steps. They need a cable and a person at the phone:

1. Open `ios/VoiceProbe/VoiceProbe.xcodeproj` in Xcode.
2. Target VoiceProbe → Signing & Capabilities → pick your team (a free personal team works).
3. Select the connected iPhone, then Run (⌘R). On first install, trust the developer in iPhone Settings → General → VPN & Device Management.
4. Press **Speak a Slovak paragraph** three times, and write down all five numbers each time.
5. Note the phone model and iOS version (Settings → General → About).

- [ ] **Step 2: Write the results**

`docs/superpowers/specs/2026-09-28-ios-m0-results.md`, filled in from the run, with no number that was not measured:

```markdown
# iOS Milestone 0 — results

Phone: <model>, iOS <version>. Voice: sk_SK-lili-medium. Paragraph: 312 characters.

| Run | Realtime factor | Audio | Synthesis | Voice load | Memory |
|---|---|---|---|---|---|
| 1 | | | | | |
| 2 | | | | | |
| 3 | | | | | |

Parity with Piper (kit tests): phonemes <n>/<n> sentences identical, ids identical.
Sounds like the Mac voice (by ear): yes / no.

## Gate

- espeak-ng builds and runs on iOS: yes / no
- Realtime factor ≥ 3×: yes / no (median of the three runs)
- Peak memory under 300 MB: yes / no

Decision: **go to Milestone 1** / **re-plan**, because <one sentence>.
```

- [ ] **Step 3: Decide**

- **All three gate lines are yes:** write the Milestone 1 plan (reading rules in Swift with shared fixtures) from the spec.
- **Speed below 3×:** before re-planning, try `threads: 4` in `Speaker` and a second run. Then bring the numbers to Marco with options: a lower-quality voice does not exist for Slovak, so the options are longer conversions in the background, or converting on the Mac only.
- **espeak-ng does not build:** re-plan. The alternative is the phoneme ids precomputed on the Mac, which would drop on-device conversion.

- [ ] **Step 4: Commit**

```bash
git add docs/superpowers/specs/2026-09-28-ios-m0-results.md
git commit -m "docs: iOS milestone 0 results and gate decision"
```
