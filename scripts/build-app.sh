#!/bin/sh
set -e
cd "$(dirname "$0")/.."
swift build --build-system native -c release --product ClipboardManager
ID=dev.senkenn.clipboard-manager
APP=build/ClipboardManager.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/ClipboardManager "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
IDENTITY=$(sh scripts/signing-identity.sh)
SHA=${IDENTITY%% *}
codesign --force --sign "$SHA" --keychain "${IDENTITY#* }" --identifier "$ID" --timestamp=none \
	-r="designated => identifier \"$ID\" and certificate leaf = H\"$SHA\"" "$APP"
codesign --verify --strict --verbose=2 "$APP"
echo "built $APP ($(du -sh "$APP" | cut -f1))"
