#!/bin/bash
# Build the disk image: the app, and somewhere to drag it.
#
# Nothing else goes on the image. No installer script, no readme. A window with
# an app icon and an Applications folder is the pattern every Mac user already
# knows, and anything extra -- particularly a script that opens a Terminal --
# reads as untrustworthy, which is the opposite of what an installer should do.
#
# The drag also matters technically: macOS translocates a quarantined app that
# is launched from where it was downloaded, running it from a randomised
# read-only path that would break the converter's relative paths. Moving the
# app in Finder is exactly what tells macOS not to do that.
set -euo pipefail

APP="${1:?usage: build-dmg.sh /path/to/Audiobookify.app [out.dmg]}"
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="${2:-$HERE/../dist/Audiobookify.dmg}"
VOLUME="Audiobookify"

mkdir -p "$(dirname "$OUT")"
STAGE=$(mktemp -d)
SCRATCH=$(mktemp -d)/rw.dmg
trap 'rm -rf "$STAGE" "$(dirname "$SCRATCH")"' EXIT

cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

# Build read-write first so Finder can be asked to lay the window out, then
# compress. A plain one-shot `hdiutil create` cannot carry window geometry.
SIZE=$(( $(du -sm "$STAGE" | cut -f1) + 60 ))
hdiutil create -volname "$VOLUME" -srcfolder "$STAGE" -ov \
    -format UDRW -size "${SIZE}m" -quiet "$SCRATCH"

# Deliberately NOT -nobrowse: Finder cannot lay out a volume it has been told
# to ignore, and `tell disk "..."` simply fails against one.
MOUNT=$(hdiutil attach "$SCRATCH" -noverify -noautoopen | \
        sed -n 's|.*\(/Volumes/.*\)|\1|p' | tail -1)
sleep 2   # give Finder a moment to notice the new volume

layout_applied="no"
if [ -n "$MOUNT" ]; then
    # Finder scripting is unavailable in some automated contexts. A plain image
    # still installs correctly, so a failure here is cosmetic, not fatal.
    if osascript >/dev/null 2>&1 <<APPLESCRIPT
tell application "Finder"
    tell disk "$VOLUME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {200, 150, 800, 540}
        set theViewOptions to the icon view options of container window
        set arrangement of theViewOptions to not arranged
        set icon size of theViewOptions to 128
        set position of item "Audiobookify.app" of container window to {150, 190}
        set position of item "Applications" of container window to {450, 190}
        update without registering applications
        close
    end tell
end tell
APPLESCRIPT
    then
        layout_applied="yes"
    fi
    sync
    hdiutil detach "$MOUNT" -quiet || hdiutil detach "$MOUNT" -force -quiet
fi

rm -f "$OUT"
hdiutil convert "$SCRATCH" -format UDZO -imagekey zlib-level=9 -ov -quiet -o "$OUT"

echo "==> $OUT ($(du -h "$OUT" | cut -f1))  window layout: $layout_applied"
