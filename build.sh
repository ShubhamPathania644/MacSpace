#!/bin/bash
# Builds build/MacSpace.app (Apple Silicon + Intel) using only the Xcode Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/MacSpace.app"

echo "▸ Compiling (release)…"
# Multi-arch in one go needs full Xcode, so build each slice and merge with lipo.
swift build -c release --triple arm64-apple-macosx14.0
swift build -c release --triple x86_64-apple-macosx14.0

echo "▸ Assembling ${APP}…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create \
  .build/arm64-apple-macosx/release/MacSpace \
  .build/x86_64-apple-macosx/release/MacSpace \
  -output "$APP/Contents/MacOS/MacSpace"
cp Support/Info.plist "$APP/Contents/Info.plist"

echo "▸ Rendering icon…"
ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET"
swift Support/make_icon.swift "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

echo "▸ Signing (ad-hoc)…"
codesign --force --sign - "$APP"

echo "✓ Built $APP"
echo "  Run it:      open $APP"
echo "  Install it:  cp -R $APP /Applications/"
