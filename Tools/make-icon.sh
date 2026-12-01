#!/bin/bash
# Rebuilds Resources/AppIcon.icns and Resources/icon-1024.png from a square
# source image: masks it into the macOS icon grid, then produces every iconset
# size. Needs only the toolchain the app already requires.
#
# Usage: Tools/make-icon.sh <source-square-image>
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="${1:-}"
if [ -z "$SRC" ] || [ ! -f "$SRC" ]; then
    echo "usage: Tools/make-icon.sh <source-square-image>" >&2
    exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

swift Tools/Squircle.swift "$SRC" "$TMP/master.png"

ICONSET="$TMP/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$TMP/master.png" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" "$TMP/master.png" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done

iconutil -c icns "$ICONSET" -o Resources/AppIcon.icns
cp "$TMP/master.png" Resources/icon-1024.png

echo "Wrote Resources/AppIcon.icns and Resources/icon-1024.png"
