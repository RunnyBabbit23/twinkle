#!/usr/bin/env bash
# One-time: create a self-signed code-signing identity for Twinkle in a
# private keychain inside this project (.signing/). Signing every build with
# the same identity keeps macOS permissions (Accessibility) valid across
# rebuilds; ad-hoc signatures change on every build and lose them.
# Touches nothing outside this folder: not your login keychain, not trust settings.
set -euo pipefail
cd "$(dirname "$0")"

DIR=".signing"
NAME="Twinkle Local Signing"
KEYCHAIN="$PWD/$DIR/twinkle.keychain-db"

if [[ -f "$KEYCHAIN" ]]; then
    echo "Signing identity already exists in $KEYCHAIN"
    exit 0
fi

mkdir -p "$DIR"
chmod 700 "$DIR"
PASS="$(openssl rand -hex 16)"
printf '%s' "$PASS" > "$DIR/keychain-password"
chmod 600 "$DIR/keychain-password"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/cert.cnf" <<EOF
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

openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -config "$TMP/cert.cnf" 2>/dev/null
P12PASS="$(openssl rand -hex 8)"
openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
    -name "$NAME" -out "$TMP/id.p12" -passout "pass:$P12PASS" \
    $(openssl pkcs12 -help 2>&1 | grep -q -- -legacy && echo -legacy)

security create-keychain -p "$PASS" "$KEYCHAIN"
security set-keychain-settings "$KEYCHAIN"            # no auto-lock
security unlock-keychain -p "$PASS" "$KEYCHAIN"
security import "$TMP/id.p12" -k "$KEYCHAIN" -P "$P12PASS" -T /usr/bin/codesign >/dev/null
# Let codesign use the key without a GUI prompt.
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$PASS" "$KEYCHAIN" >/dev/null

echo "Created \"$NAME\" in $KEYCHAIN"
