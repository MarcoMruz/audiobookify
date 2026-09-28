#!/bin/bash
# Swift-side logic tests. The UI is verified by building and launching the app;
# this covers the parts with real logic in them: event decoding, file
# acceptance, time phrasing, and the no-jargon rule on user-facing strings.
set -euo pipefail
cd "$(dirname "$0")"
OUT=$(mktemp -d)
xcrun swiftc -O -o "$OUT/run" \
  Audiobookify/Models/SidecarEvent.swift \
  Audiobookify/Models/ConversionModel.swift \
  Audiobookify/Models/LibraryFormat.swift \
  Audiobookify/Models/ChapterActions.swift \
  Audiobookify/Models/PlaybackQueue.swift \
  Audiobookify/Models/ListeningRecord.swift \
  Audiobookify/Services/ListeningStore.swift \
  Audiobookify/Models/ChapterListLayout.swift \
  Audiobookify/Models/ConversionJob.swift \
  Audiobookify/Services/Sidecar.swift \
  Audiobookify/Services/Notifier.swift \
  Audiobookify/Services/Sharing.swift \
  Audiobookify/Services/AppleBooks.swift \
  Tests/main.swift \
  -framework Foundation -framework AppKit -framework SwiftUI -framework CryptoKit
"$OUT/run"
