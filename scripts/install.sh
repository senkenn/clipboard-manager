#!/bin/sh
set -e
cd "$(dirname "$0")/.."
DEST="$HOME/Applications/ClipboardManager.app"
pkill -x ClipboardManager || true
while [ -n "$(lsappinfo find bundleid=dev.senkenn.clipboard-manager)" ]; do sleep 0.1; done
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
ditto build/ClipboardManager.app "$DEST"
"$DEST/Contents/MacOS/ClipboardManager" --register-login-item
open "$DEST"
echo "installed $DEST"
