#!/bin/bash
# The whole pipeline: build, bundle, sign, package.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$HERE/../app"
BUILD="$APP_DIR/build-release"
APP="$BUILD/Build/Products/Release/Audiobookify.app"

echo "=============== 1/5  Building the app ==============="
(cd "$APP_DIR" && xcodegen generate >/dev/null)
xcodebuild -project "$APP_DIR/Audiobookify.xcodeproj" -scheme "Audiobookify Mac" \
    -configuration Release -derivedDataPath "$BUILD" \
    DEVELOPMENT_TEAM=TBW9DM524F -allowProvisioningUpdates build > /tmp/audiobookify-build.log 2>&1 \
    || { tail -30 /tmp/audiobookify-build.log; exit 1; }
echo "==> $APP"

echo "=============== 2/5  Bundling the converter ==============="
"$HERE/bundle-sidecar.sh" "$APP"

echo "=============== 3/5  Bundling ffmpeg ==============="
"$HERE/bundle-ffmpeg.sh" "$APP"

echo "=============== 4/5  Signing ==============="
"$HERE/sign.sh" "$APP"

echo "=============== 5/5  Disk image ==============="
"$HERE/build-dmg.sh" "$APP"

echo
echo "App size: $(du -sh "$APP" | cut -f1)"
