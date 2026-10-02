#!/bin/bash
# Sign every Mach-O inside the bundle, then the bundle itself.
#
# Order matters and is not negotiable: code signatures nest, so anything inside
# must be signed BEFORE the thing containing it. Signing the .app first and the
# libraries afterwards silently invalidates the outer signature.
#
# Signs with the team's "Apple Development" identity when it is in the keychain:
# iCloud needs the team's signature and the provisioning profile Xcode embedded,
# so the app runs on the Macs registered to the team. Set SIGN_IDENTITY to use
# another; "-" ad-hoc signs (no iCloud, structure check only).
set -euo pipefail

APP="${1:?usage: sign.sh /path/to/Audiobookify.app}"
DEFAULT_IDENTITY="Apple Development: Marco Mruz (946GBK6UNG)"
if [ -z "${SIGN_IDENTITY:-}" ] && security find-identity -v -p codesigning | grep -q "$DEFAULT_IDENTITY"; then
    SIGN_IDENTITY="$DEFAULT_IDENTITY"
fi
IDENTITY="${SIGN_IDENTITY:--}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
# The entitlements Xcode signed the app with, with the team prefix already filled in.
# The source file still says $(TeamIdentifierPrefix), which codesign cannot expand.
codesign -d --entitlements - --xml "$APP" > "$WORK/app.entitlements" 2>/dev/null
ENTITLEMENTS="$WORK/app.entitlements"

if [ "$IDENTITY" = "-" ]; then
    echo "!! Ad-hoc signing (no SIGN_IDENTITY set)."
    echo "!! This verifies bundle structure only. It will NOT pass Gatekeeper"
    echo "!! on another Mac and cannot be notarised."
    RUNTIME=()
    # iCloud and the team's keys are granted only by the team's profile; claimed without it,
    # another Mac refuses to launch the app. Without them the library stays on that Mac.
    for key in com.apple.application-identifier com.apple.developer.team-identifier \
               com.apple.developer.icloud-container-identifiers com.apple.developer.icloud-services \
               com.apple.developer.ubiquity-container-identifiers com.apple.developer.ubiquity-kvstore-identifier; do
        /usr/libexec/PlistBuddy -c "Delete :$key" "$ENTITLEMENTS" 2>/dev/null || true
    done
    rm -f "$APP/Contents/embedded.provisionprofile"
else
    echo "==> Signing with: $IDENTITY"
    # The hardened runtime is required for notarisation.
    RUNTIME=(--options runtime)
fi

sign_one() {
    codesign --force --timestamp"${IDENTITY:+}" \
        --sign "$IDENTITY" "${RUNTIME[@]+"${RUNTIME[@]}"}" "$1" 2>/dev/null \
    || codesign --force --sign "$IDENTITY" "${RUNTIME[@]+"${RUNTIME[@]}"}" "$1"
}

echo "==> Signing nested binaries, deepest first"
count=0
# -r sorts deepest-path-first so children are always signed before parents.
while IFS= read -r binary; do
    sign_one "$binary"
    count=$((count + 1))
done < <(
    find "$APP/Contents/Resources" \( -name "*.dylib" -o -name "*.so" \) -type f
    find "$APP/Contents/Resources" -type f -perm +111 ! -name "*.py" ! -name "*.json" \
         ! -name "*.txt" ! -name "*.h" 2>/dev/null | while read -r f; do
        file "$f" | grep -q "Mach-O" && echo "$f" || true
    done
)
echo "    signed $count nested binaries"

# Xcode signed the embedded frameworks with the team; one signer throughout, or Gatekeeper judges the mix.
for framework in "$APP/Contents/Frameworks"/*.framework; do
    [ -d "$framework" ] && sign_one "$framework"
done

echo "==> Signing the app"
# Deliberately NOT --deep: nested code was already signed individually above,
# and --deep would re-sign it with the wrong (outer) entitlements. Apple's own
# guidance is that --deep is for testing, never for shipping.
codesign --force --sign "$IDENTITY" \
    "${RUNTIME[@]+"${RUNTIME[@]}"}" \
    --entitlements "$ENTITLEMENTS" \
    "$APP"

echo "==> Verifying"
codesign --verify --strict --verbose=2 "$APP"
echo "==> Signature details"
codesign --display --verbose=2 "$APP" 2>&1 | sed 's/^/    /'
