#!/bin/sh
# install.sh <signed app>
set -e
DEST="$HOME/Applications/ClipboardManager.app"
pkill -x ClipboardManager || true
while [ -n "$(lsappinfo find bundleid=dev.senkenn.clipboard-manager)" ]; do sleep 0.1; done
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
ditto "$1" "$DEST"
"$DEST/Contents/MacOS/ClipboardManager" --register-login-item
open "$DEST"
echo "installed $DEST"
