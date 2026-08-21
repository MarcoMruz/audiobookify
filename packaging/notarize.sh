#!/bin/bash
# Submit to Apple, wait for the result, then staple the ticket to the disk
# image so it validates without a network round-trip on the user's Mac.
#
# Requires, all of which need a paid Apple Developer Program membership:
#   SIGN_IDENTITY   "Developer ID Application: Your Name (TEAMID)"
#   AC_KEYCHAIN_PROFILE  a profile stored once with:
#       xcrun notarytool store-credentials "audiobookify" \
#           --apple-id you@example.com --team-id TEAMID \
#           --password <app-specific-password>
set -euo pipefail

DMG="${1:?usage: notarize.sh /path/to/Audiobookify.dmg}"
PROFILE="${AC_KEYCHAIN_PROFILE:?set AC_KEYCHAIN_PROFILE (see notarytool store-credentials)}"

echo "==> Submitting (this can take several minutes)"
xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait

echo "==> Stapling"
xcrun stapler staple "$DMG"

echo "==> Verifying as Gatekeeper would see it"
xcrun stapler validate "$DMG"
spctl --assess --type open --context context:primary-signature -vv "$DMG"
