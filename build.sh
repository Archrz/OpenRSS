#!/bin/sh
set -e
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
cd "$(dirname "$0")"
swift build -c release --arch arm64 --arch x86_64
rm -rf OpenRSS.app
mkdir -p OpenRSS.app/Contents/MacOS OpenRSS.app/Contents/Resources
cp "$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/OpenRSS" OpenRSS.app/Contents/MacOS/
cp packaging/macos/Info.plist OpenRSS.app/Contents/Info.plist
cp packaging/macos/AppIcon.icns OpenRSS.app/Contents/Resources/
SIGN_ID="${SIGN_ID:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development:.*\)"/\1/p' | head -1)}"
codesign --force -s "${SIGN_ID:--}" OpenRSS.app
