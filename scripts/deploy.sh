#!/bin/bash
set -euo pipefail

APP_NAME="trackpad-volume"
SRC_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DEST_DIR="$HOME/Applications"
BUNDLE_DIR="$DEST_DIR/$APP_NAME.app"
LEGACY_AGENT="$HOME/Library/LaunchAgents/com.user.trackpad-volume.plist"

SIGN_IDENTITY="TrackpadVolume Dev"

echo "==> Checking code signing identity..."
touch /tmp/.signtest
if ! codesign -fs "$SIGN_IDENTITY" --timestamp=none /tmp/.signtest 2>/dev/null; then
    rm -f /tmp/.signtest
    echo "ERROR: Cannot sign with '$SIGN_IDENTITY'."
    echo "Create it in Keychain Access → Certificate Assistant → Create a Certificate"
    echo "  Name: $SIGN_IDENTITY | Type: Self Signed Root | Cert Type: Code Signing"
    exit 1
fi
rm -f /tmp/.signtest

echo "==> Building release binary..."
swift build -c release --package-path "$SRC_DIR"

echo "==> Stopping running instance (if any)..."
pkill -x "$APP_NAME" 2>/dev/null || true

echo "==> Migrating off legacy LaunchAgent (if present)..."
if [ -f "$LEGACY_AGENT" ]; then
    launchctl bootout "gui/$(id -u)" "$LEGACY_AGENT" 2>/dev/null || true
    rm -f "$LEGACY_AGENT"
    echo "    Removed $LEGACY_AGENT (launch-at-login now uses SMAppService)"
fi

echo "==> Copying to $BUNDLE_DIR..."
rm -rf "$BUNDLE_DIR"
mkdir -p "$BUNDLE_DIR/Contents/MacOS"
cp "$SRC_DIR/.build/release/$APP_NAME" "$BUNDLE_DIR/Contents/MacOS/$APP_NAME"
cp "$SRC_DIR/Info.plist" "$BUNDLE_DIR/Contents/Info.plist"

echo "==> Signing app bundle..."
codesign -fs "$SIGN_IDENTITY" "$BUNDLE_DIR"

echo "==> Registering Launch at Login (SMAppService)..."
"$BUNDLE_DIR/Contents/MacOS/$APP_NAME" --register-login-item \
    || echo "    Registration failed — enable it from the menu bar icon instead."

echo "==> Launching..."
open "$BUNDLE_DIR"

echo "==> Done. Binary at: $BUNDLE_DIR/Contents/MacOS/$APP_NAME"
echo ""
echo "To quit: use the menu bar icon. To disable auto-start: toggle 'Launch at Login' there."
