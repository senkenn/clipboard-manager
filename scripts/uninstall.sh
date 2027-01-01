#!/bin/sh
set -e
pkill -x ClipboardManager || true
rm -rf "$HOME/Applications/ClipboardManager.app"
tccutil reset Accessibility dev.senkenn.clipboard-manager
echo "uninstalled (history is kept in ~/Library/Application Support/dev.senkenn.clipboard-manager)"
