#!/usr/bin/env bash
# Build Twinkle.app with swiftc (no Xcode project), install it to
# /Applications, and launch it. With --no-install it only builds.
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="Twinkle"
BUNDLE_ID="com.chuck.twinkle"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
INSTALL_DIR="/Applications"
ARCH="$(uname -m)"

echo "==> Cleaning"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "==> Compiling ($ARCH)"
swiftc -O \
    -target "$ARCH-apple-macos13.0" \
    -framework AppKit -framework QuartzCore -framework SwiftUI -framework ServiceManagement \
    -o "$APP/Contents/MacOS/$APP_NAME" \
    Sources/*.swift

echo "==> Bundling"
cp Info.plist "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist" >/dev/null
printf 'APPL????' > "$APP/Contents/PkgInfo"
KEYCHAIN="$PWD/.signing/twinkle.keychain-db"
DEVID="$(security find-identity -v -p codesigning | awk '/Developer ID Application/ && !n++ {print $2}')"
if [[ -n "$DEVID" ]]; then
    codesign --force --options runtime --timestamp --sign "$DEVID" "$APP"
elif [[ -f "$KEYCHAIN" ]]; then
    # A stable identity keeps the Accessibility permission across rebuilds
    # (create it once with ./setup-signing.sh).
    # codesign only finds identities in keychains on the search list, so add
    # ours for the moment of signing and always put the list back afterwards.
    ORIGINAL_KEYCHAINS=()
    while IFS= read -r k; do ORIGINAL_KEYCHAINS+=("$(echo "$k" | tr -d ' "')"); done \
        < <(security list-keychains -d user)
    restore_keychains() { security list-keychains -d user -s "${ORIGINAL_KEYCHAINS[@]}"; }
    trap restore_keychains EXIT
    security unlock-keychain -p "$(cat .signing/keychain-password)" "$KEYCHAIN"
    security list-keychains -d user -s "${ORIGINAL_KEYCHAINS[@]}" "$KEYCHAIN"
    IDENTITY="$(security find-identity -p codesigning "$KEYCHAIN" | awk '/Twinkle Local Signing/ {print $2; exit}')"
    codesign --force --keychain "$KEYCHAIN" --sign "$IDENTITY" "$APP"
    restore_keychains
    trap - EXIT
else
    codesign --force --sign - "$APP"
fi

if [[ "${1:-}" == "--no-install" ]]; then
    echo "Built: $APP"
    exit 0
fi

echo "==> Stopping any running copy"
if pgrep -xq "$APP_NAME"; then
    osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        pgrep -xq "$APP_NAME" || break
        sleep 0.3
    done
fi

echo "==> Installing to $INSTALL_DIR"
rm -rf "$INSTALL_DIR/$APP_NAME.app"
cp -R "$APP" "$INSTALL_DIR/"

echo "==> Launching"
open "$INSTALL_DIR/$APP_NAME.app"
echo "Done: $INSTALL_DIR/$APP_NAME.app"
