#!/bin/sh
# Prints "<certificate SHA-1> <keychain path>", creating the self-signed certificate on first use.
set -e
DIR="$HOME/.local/share/clipboard-manager-signing"
KEYCHAIN="$DIR/signing.keychain-db"
PASSWORD_FILE="$DIR/keychain-password"
NAME="Clipboard Manager Local Signing"

if [ ! -f "$KEYCHAIN" ]; then
	umask 077
	mkdir -p "$DIR"
	TMP=$(mktemp -d)
	trap 'rm -rf "$TMP"' EXIT
	/usr/bin/openssl rand -hex 24 > "$PASSWORD_FILE"
	PASSWORD=$(cat "$PASSWORD_FILE")
	cat > "$TMP/openssl.cnf" <<-EOF
		[req]
		distinguished_name = dn
		x509_extensions = ext
		prompt = no
		[dn]
		CN = $NAME
		[ext]
		basicConstraints = critical, CA:false
		keyUsage = critical, digitalSignature
		extendedKeyUsage = critical, codeSigning
	EOF
	/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$TMP/openssl.cnf" \
		-keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2> /dev/null
	/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -name "$NAME" \
		-out "$TMP/identity.p12" -passout "file:$PASSWORD_FILE"
	security create-keychain -p "$PASSWORD" "$KEYCHAIN"
	security import "$TMP/identity.p12" -k "$KEYCHAIN" -P "$PASSWORD" -T /usr/bin/codesign > /dev/null
	security set-key-partition-list -S apple-tool:,apple: -s -k "$PASSWORD" "$KEYCHAIN" > /dev/null
fi
security unlock-keychain -p "$(cat "$PASSWORD_FILE")" "$KEYCHAIN"
SHA=$(security find-certificate -c "$NAME" -Z "$KEYCHAIN" | awk '/SHA-1 hash:/ {print $3}')
echo "$SHA $KEYCHAIN"
