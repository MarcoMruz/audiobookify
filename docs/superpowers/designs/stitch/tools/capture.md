# Recapturing the screens

Real screenshots only. Paths below use `$D` for a scratch folder and `$SP` for the
cached SwiftPM checkouts (the onnxruntime repo is gone from GitHub; build offline:
`-clonedSourcePackagesDirPath $SP -disableAutomaticPackageResolution -skipPackageUpdates`).

## iPhone, current
1. Build and install "Audiobookify iPhone" on a simulator; seed the library folder with real
   `audiobook.json` + `cover.jpg` and silent `.m4a` stand-ins (ffmpeg `anullsrc`, 30 min).
2. Copy `../prototype/DesignShots.swift.txt` to `ios/Audiobookify/UITests/DesignShots.swift`,
   `xcodegen generate`, then run `DesignShots/testTakeShots` with
   `TEST_RUNNER_SHOTS_DIR=$D/shots`.
3. Confirm, voices and loading: `ScreenSnapshots` (scheme "Audiobookify iPhone") writes
   `abk-*.png` into the app's tmp folder.

## iPhone, new
1. Copy `../prototype/ReadingPrototype-iOS.swift.txt` to `ios/Audiobookify/Sources/Views/ReadingPrototype.swift`
   and apply the iOS half of `../prototype/launch-hooks.patch` (`PROTO=<id>` shows one screen).
2. Run `ProtoShots/testProtoScreens` with `TEST_RUNNER_PROTO_SCREENS=R01,R02,…`.

## Mac
Build "Audiobookify Mac" with `CODE_SIGN_IDENTITY=- CODE_SIGN_ENTITLEMENTS=` (no profile
needed), run the binary with `PROTO=M01…M05` (new) or `OFFER=<book>` (book ready), and
`screencapture -o -l <window id>`.

## Upload
`python3 tools/upload.py <projectId> <png> "<Id> <name>" MOBILE|DESKTOP` creates a
screen and replaces its picture with the PNG (byte-identical) and its HTML with the
image. Reads the Stitch key from `~/.claude.json`; never commit it.

Revert all app changes afterwards (`git checkout`, delete the copied files).
