#!/bin/sh
# sign.sh <app>: signs with the certificate kept on this Mac, so permissions survive updates.
set -e
ID=dev.senkenn.clipboard-manager
IDENTITY=$(sh "$(dirname "$0")/signing-identity.sh")
SHA=${IDENTITY%% *}
codesign --force --sign "$SHA" --keychain "${IDENTITY#* }" --identifier "$ID" --timestamp=none \
	-r="designated => identifier \"$ID\" and certificate leaf = H\"$SHA\"" "$1"
codesign --verify --strict --verbose=2 "$1"
