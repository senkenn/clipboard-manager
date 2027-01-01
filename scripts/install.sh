#!/bin/sh
set -e
cd "$(dirname "$0")/.."
DEST="$HOME/Applications/ClipboardManager.app"
pkill -x ClipboardManager || true
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
ditto build/ClipboardManager.app "$DEST"
open "$DEST"
echo "installed $DEST"
