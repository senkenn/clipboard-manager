#!/bin/sh
set -e
cd "$(dirname "$0")/.."
swift build --build-system native -c release --product ClipboardManager
APP=build/ClipboardManager.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/ClipboardManager "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
sh scripts/sign.sh "$APP"
echo "built $APP ($(du -sh "$APP" | cut -f1))"
