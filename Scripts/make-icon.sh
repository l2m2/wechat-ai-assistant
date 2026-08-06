#!/usr/bin/env bash
set -euo pipefail

# Rasterize Resources/AppIcon.svg into a full macOS .iconset and pack it into
# Resources/AppIcon.icns. Uses only built-in `sips` + `iconutil` (no extra deps).
# Each size is rendered straight from the SVG (not downscaled) for max sharpness.
#
# Run this after editing AppIcon.svg; the produced .icns is what build-app.sh ships.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SVG="$ROOT/Resources/AppIcon.svg"
ICONSET="$(mktemp -d)/AppIcon.iconset"
OUT="$ROOT/Resources/AppIcon.icns"

mkdir -p "$ICONSET"

# name          px
render() {
    local name="$1" px="$2"
    sips -s format png -z "$px" "$px" "$SVG" --out "$ICONSET/$name" >/dev/null
}

render icon_16x16.png        16
render icon_16x16@2x.png      32
render icon_32x32.png         32
render icon_32x32@2x.png      64
render icon_128x128.png      128
render icon_128x128@2x.png   256
render icon_256x256.png      256
render icon_256x256@2x.png   512
render icon_512x512.png      512
render icon_512x512@2x.png  1024

iconutil -c icns "$ICONSET" -o "$OUT"
echo "==> wrote $OUT"

# Menu-bar status item glyph: 36px (18pt @2x) template PNG rendered from its SVG.
sips -s format png -z 36 36 "$ROOT/Resources/StatusBarIcon.svg" \
    --out "$ROOT/Resources/StatusBarIcon.png" >/dev/null
echo "==> wrote $ROOT/Resources/StatusBarIcon.png"
