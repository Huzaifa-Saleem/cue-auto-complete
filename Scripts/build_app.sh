#!/usr/bin/env bash
#
# build_app.sh — compile Cue and assemble a runnable, ad-hoc-signed .app bundle.
#
# Usage:
#   ./Scripts/build_app.sh            # release build -> dist/Cue.app
#   ./Scripts/build_app.sh --debug    # debug build
#   ./Scripts/build_app.sh --run      # build, then (re)launch the app
#
set -euo pipefail

# --- Config -----------------------------------------------------------------
APP_NAME="Cue"
BUNDLE_ID="io.infinitygames.cue"
VERSION="${CUE_VERSION:-0.1.0}"
BUILD="${CUE_BUILD:-1}"
MIN_MACOS="14.0"

# --- Args -------------------------------------------------------------------
CONFIG="release"
DO_RUN=0
for arg in "$@"; do
  case "$arg" in
    --debug)   CONFIG="debug" ;;
    --release) CONFIG="release" ;;
    --run)     DO_RUN=1 ;;
    *) echo "Unknown argument: $arg" >&2; exit 2 ;;
  esac
done

# --- Paths ------------------------------------------------------------------
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
CONTENTS="$APP/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RES_DIR="$CONTENTS/Resources"

# --- Build ------------------------------------------------------------------
echo "▶ Building $APP_NAME ($CONFIG)…"
swift build -c "$CONFIG"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
BIN="$BIN_DIR/$APP_NAME"
if [[ ! -x "$BIN" ]]; then
  echo "✗ Built binary not found at $BIN" >&2
  exit 1
fi

# --- Assemble bundle --------------------------------------------------------
echo "▶ Assembling bundle…"
rm -rf "$APP"
mkdir -p "$MACOS_DIR" "$RES_DIR"
cp "$BIN" "$MACOS_DIR/$APP_NAME"

# Bundle icon, if present.
ICON_KEY=""
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
  cp "$ROOT/Resources/AppIcon.icns" "$RES_DIR/AppIcon.icns"
  ICON_KEY="
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>"
fi

cat > "$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$BUILD</string>
    <key>LSMinimumSystemVersion</key>
    <string>$MIN_MACOS</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>© 2026 Huzaifa Saleem. MIT licensed.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>$APP_NAME inserts accepted suggestions into the app you are typing in.</string>
    <key>NSMicrophoneUsageDescription</key>
    <string>$APP_NAME transcribes your speech to text on-device when you use dictation.</string>$ICON_KEY
</dict>
</plist>
PLIST

# Mark the bundle as an app (helps Finder/Launch Services).
printf 'APPL????' > "$CONTENTS/PkgInfo"

# --- Sign -------------------------------------------------------------------
# Prefer a STABLE signing identity so the code identity (and thus the granted
# Accessibility / Input Monitoring permissions) persist across rebuilds. Order:
#   1) $CUE_SIGN_IDENTITY if set
#   2) an "Apple Development" identity from the keychain
#   3) ad-hoc (identity changes every build → permissions reset each rebuild)
SIGN_ID="${CUE_SIGN_IDENTITY:-}"
if [[ -z "$SIGN_ID" ]]; then
  # `|| true` so a no-match under `set -euo pipefail` (e.g. on CI, where no
  # "Apple Development" identity exists) doesn't abort the build — we fall back
  # to ad-hoc signing instead.
  SIGN_ID="$(security find-identity -v -p codesigning 2>/dev/null \
    | grep "Apple Development" | head -1 | sed -E 's/.*"(.*)"$/\1/' || true)"
fi
if [[ -n "$SIGN_ID" ]]; then
  echo "▶ Signing with: $SIGN_ID"
  codesign --force --sign "$SIGN_ID" "$APP"
else
  echo "▶ Signing (ad-hoc — permissions will reset each rebuild)…"
  codesign --force --sign - "$APP"
fi

echo "✓ Built $APP"

# --- Run --------------------------------------------------------------------
if [[ "$DO_RUN" -eq 1 ]]; then
  echo "▶ Launching…"
  # Quit any running instance first so the new build takes over the status item.
  osascript -e "tell application \"$APP_NAME\" to quit" >/dev/null 2>&1 || true
  pkill -x "$APP_NAME" >/dev/null 2>&1 || true
  sleep 0.3
  open "$APP"
fi
