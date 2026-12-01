#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
APP="build/Backstage.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN_DIR/Backstage" "$APP/Contents/MacOS/Backstage"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then
    cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Ad-hoc signature so macOS treats the bundle as a stable app identity.
codesign --force --sign - "$APP" >/dev/null 2>&1 || true

echo "Built: $APP"
