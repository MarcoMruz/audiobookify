#!/bin/bash
# Swift-side logic checks (Tests/main.swift) over the app's logic files, built with
# the kit. The UI is verified by building and launching the app.
set -euo pipefail
cd "$(dirname "$0")"
xcodegen generate >/dev/null
xcodebuild -project Audiobookify.xcodeproj -scheme AudiobookifyChecks -configuration Debug \
    -derivedDataPath build build > /tmp/audiobookify-checks.log 2>&1 \
    || { grep -E "error:" /tmp/audiobookify-checks.log | sort -u | head -20; exit 1; }
build/Build/Products/Debug/AudiobookifyChecks
