#!/usr/bin/env bash
#
# package_dmg.sh — build Cue and package it into a distributable .dmg.
#
# Plain (ad-hoc) build:
#   ./Scripts/package_dmg.sh
#
# Signed + notarized build (recommended for sharing — needs an Apple Developer
# account):
#   CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
#   NOTARY_PROFILE="cue-notary" \
#   ./Scripts/package_dmg.sh
#
# Where NOTARY_PROFILE is a keychain profile previously stored with:
#   xcrun notarytool store-credentials cue-notary \
#     --apple-id you@example.com --team-id TEAMID --password <app-specific-pw>
#
set -euo pipefail

APP_NAME="Cue"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
DMG="$DIST/$APP_NAME.dmg"

# 1) Build the .app bundle (release).
"$ROOT/Scripts/build_app.sh"

# 2) Optionally re-sign with a Developer ID + hardened runtime for Gatekeeper.
if [[ -n "${CODESIGN_IDENTITY:-}" ]]; then
  echo "▶ Signing with Developer ID + hardened runtime…"
  codesign --force --deep --options runtime --timestamp \
    --sign "$CODESIGN_IDENTITY" "$APP"
  codesign --verify --strict --verbose=2 "$APP"
else
  echo "ⓘ No CODESIGN_IDENTITY set — using the ad-hoc signature (local use only)."
fi

# 3) Build the DMG (app + Applications drop target).
echo "▶ Building DMG…"
STAGING="$(mktemp -d)"
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
rm -f "$DMG"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGING"
echo "✓ Built $DMG"

# 4) Optionally notarize + staple.
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  echo "▶ Submitting for notarization (profile: $NOTARY_PROFILE)…"
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  echo "▶ Stapling…"
  xcrun stapler staple "$DMG"
  xcrun stapler validate "$DMG"
  echo "✓ Notarized and stapled."
else
  echo "ⓘ No NOTARY_PROFILE set — skipping notarization."
  echo "  Unsigned/unnotarized DMGs trigger Gatekeeper warnings on other Macs."
fi
