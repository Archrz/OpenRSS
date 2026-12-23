#!/bin/sh
set -e
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
cd "$(dirname "$0")"
swift build -c release --arch arm64 --arch x86_64
rm -rf Watchpost.app
mkdir -p Watchpost.app/Contents/MacOS Watchpost.app/Contents/Resources
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
cp "$BIN/Watchpost" "$BIN/watchpost-mcp" Watchpost.app/Contents/MacOS/
cp packaging/macos/Info.plist Watchpost.app/Contents/Info.plist
cp packaging/macos/AppIcon.icns Watchpost.app/Contents/Resources/
SIGN_ID="${SIGN_ID:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development:.*\)"/\1/p' | head -1)}"
codesign --force -s "${SIGN_ID:--}" Watchpost.app/Contents/MacOS/watchpost-mcp
codesign --force -s "${SIGN_ID:--}" Watchpost.app
