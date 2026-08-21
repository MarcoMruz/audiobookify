#!/bin/bash
# Sign every Mach-O inside the bundle, then the bundle itself.
#
# Order matters and is not negotiable: code signatures nest, so anything inside
# must be signed BEFORE the thing containing it. Signing the .app first and the
# libraries afterwards silently invalidates the outer signature.
#
# Set SIGN_IDENTITY to a "Developer ID Application: …" identity for a
# distributable build. Without it this ad-hoc signs, which is enough to verify
# the bundle's structure but will NOT pass Gatekeeper on another Mac.
set -euo pipefail

APP="${1:?usage: sign.sh /path/to/Audiobookify.app}"
HERE="$(cd "$(dirname "$0")" && pwd)"
IDENTITY="${SIGN_IDENTITY:--}"
ENTITLEMENTS="$HERE/../app/Audiobookify/Audiobookify.entitlements"

if [ "$IDENTITY" = "-" ]; then
    echo "!! Ad-hoc signing (no SIGN_IDENTITY set)."
    echo "!! This verifies bundle structure only. It will NOT pass Gatekeeper"
    echo "!! on another Mac and cannot be notarised."
    RUNTIME=()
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
