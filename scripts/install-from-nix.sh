#!/bin/sh
# Installs the app built by package.nix, unless this very build is already installed.
set -e
PATH=/usr/bin:/bin:/usr/sbin:/sbin
HERE=$(cd "$(dirname "$0")" && pwd)
APP="$HERE/../../Applications/ClipboardManager.app"
INSTALLED="$HOME/Applications/ClipboardManager.app"
NEEDS=$(plutil -extract LSMinimumSystemVersion raw "$APP/Contents/Info.plist")
if [ "$(printf '%s\n' "$NEEDS" "$(sw_vers -productVersion)" | sort -V | head -1)" != "$NEEDS" ]; then
	echo "ClipboardManager needs macOS $NEEDS; not installed."
	exit 0
fi
if [ "$(cat "$INSTALLED/Contents/Resources/nix-source" 2>/dev/null)" = "$HERE" ] && codesign --verify --strict "$INSTALLED"; then
	exit 0
fi
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
ditto "$APP" "$TMP/ClipboardManager.app"
chmod -R u+w "$TMP"
mkdir -p "$TMP/ClipboardManager.app/Contents/Resources"
echo "$HERE" > "$TMP/ClipboardManager.app/Contents/Resources/nix-source"
sh "$HERE/sign.sh" "$TMP/ClipboardManager.app"
sh "$HERE/install.sh" "$TMP/ClipboardManager.app"
