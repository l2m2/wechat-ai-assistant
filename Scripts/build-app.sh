#!/usr/bin/env bash
set -euo pipefail

# Package the SwiftPM executable into a minimal .app bundle.
# Why: macOS attaches the Screen Recording (TCC) permission to an app bundle.
# A bare `swift run` binary borrows the permission from the parent (Terminal/VS Code),
# which is unstable and wrong. With a bundle, the prompt names THIS app and the
# grant sticks to it.
#
# Usage: Scripts/build-app.sh [debug|release]   (default: debug)
# Set UNIVERSAL=1 to produce a fat arm64+x86_64 binary (used for release builds).

CONFIG="${1:-debug}"
APP_NAME="WeChatAIAssistant"
DISPLAY_NAME="接话吃草"
BUNDLE_ID="com.l2m2.wechat-ai-assistant"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

ARCH_FLAGS=()
if [ "${UNIVERSAL:-0}" = "1" ]; then
    ARCH_FLAGS=(--arch arm64 --arch x86_64)
fi

# bash 3.2 (what macOS ships) treats "${arr[@]}" on an empty array as unbound
# under `set -u`, so guard every expansion. Only the universal build fills it.
echo "==> swift build ($CONFIG${UNIVERSAL:+, universal})"
swift build -c "$CONFIG" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}

BIN_DIR="$(swift build -c "$CONFIG" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"
BIN_PATH="$BIN_DIR/$APP_NAME"
# Bundle folder is named after the display name so Finder / Launchpad show it.
# The executable inside stays $APP_NAME (must match CFBundleExecutable & the
# SwiftPM product), and the bundle id is unchanged, so TCC grants still apply.
APP_DIR="$ROOT/$DISPLAY_NAME.app"
MACOS_DIR="$APP_DIR/Contents/MacOS"
RESOURCES_DIR="$APP_DIR/Contents/Resources"

echo "==> assembling $APP_DIR"
rm -rf "$APP_DIR" "$ROOT/$APP_NAME.app"   # also drop any stale ASCII-named bundle
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
cp "$ROOT/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
cp "$ROOT/Resources/StatusBarIcon.png" "$RESOURCES_DIR/StatusBarIcon.png"

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>${DISPLAY_NAME}</string>
    <key>CFBundleDisplayName</key><string>${DISPLAY_NAME}</string>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundleExecutable</key><string>${APP_NAME}</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Prefer a stable self-signed identity so the Screen Recording / keychain
# grants survive rebuilds (ad-hoc signing changes the cdhash every build and
# re-prompts). A self-signed cert need NOT be in the system trust store for
# this — TCC matches the app against the cert-based signing requirement, which
# is stable across rebuilds regardless of trust. So we match the identity by
# name even when it is untrusted (which find-identity -v would hide) and sign
# by its SHA-1 hash. Falls back to ad-hoc when absent, keeping the repo
# portable — the cert lives only in the developer's local keychain.
SIGN_IDENTITY="${SIGN_IDENTITY:-WeChatAIAssistant Dev}"
IDENTITY_HASH="$(security find-identity -p codesigning 2>/dev/null \
    | grep -F "\"$SIGN_IDENTITY\"" | grep -oE '[0-9A-F]{40}' | head -1)"
if [ -n "$IDENTITY_HASH" ]; then
    echo "==> codesign with stable identity: $SIGN_IDENTITY ($IDENTITY_HASH)"
    codesign --force --sign "$IDENTITY_HASH" "$APP_DIR"
else
    echo "==> ad-hoc codesign (no '$SIGN_IDENTITY' identity found)"
    echo "    Screen Recording / keychain permission will re-prompt on each rebuild."
    echo "    Create a self-signed Code Signing cert named '$SIGN_IDENTITY' to make it stick."
    codesign --force --sign - "$APP_DIR"
fi

echo "==> done: $APP_DIR"
echo "Launch it with:  open \"$APP_DIR\""
