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

echo "▸ Rendering icons…"
RES="$APP/Contents/Resources"
ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET"
# Finder/Launchpad icon (light). The Dock switches to the dark one at runtime (Brand.swift).
swift Support/make_icon.swift Support/Icon/logo-light.png "$ICONSET"
iconutil -c icns "$ICONSET" -o "$RES/AppIcon.icns"
swift Support/make_icon.swift Support/Icon/logo-light.png "$RES/AppIcon-light.png"
swift Support/make_icon.swift Support/Icon/logo-dark.png "$RES/AppIcon-dark.png"
# In-app logo: 256 px is plenty for the sidebar and header.
sips -Z 256 Support/Icon/logo-light.png --out "$RES/Logo-light.png" >/dev/null
sips -Z 256 Support/Icon/logo-dark.png --out "$RES/Logo-dark.png" >/dev/null

echo "▸ Signing (ad-hoc)…"
codesign --force --sign - "$APP"

echo "✓ Built $APP"
echo "  Run it:      open $APP"
echo "  Install it:  cp -R $APP /Applications/"
