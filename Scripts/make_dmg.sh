#!/usr/bin/env bash
# Builds a universal Kymiq.app and packages it for release:
#   build/dist/Kymiq-<version>.dmg   drag-to-Applications disk image
#   build/dist/Kymiq-<version>.zip   plain zipped app
#   build/dist/SHA256SUMS.txt        checksums of both
#   build/kymiq.rb                   Homebrew cask, ready for the 17Ricker/homebrew-tap repo
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT_DIR/build/Kymiq.app"
DIST="$ROOT_DIR/build/dist"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$ROOT_DIR/Resources/Info.plist")"

"$ROOT_DIR/Scripts/bundle_app.sh" --universal

rm -rf "$DIST"
mkdir -p "$DIST"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

echo "==> Creating Kymiq-$VERSION.dmg..."
ditto "$APP" "$STAGE/Kymiq.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "Kymiq $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO \
    -ov "$DIST/Kymiq-$VERSION.dmg"

echo "==> Creating Kymiq-$VERSION.zip..."
ditto -c -k --keepParent "$APP" "$DIST/Kymiq-$VERSION.zip"

# Leave no second launchable copy around: two running Kymiq instances capture each other's audio.
rm -rf "$APP"

(cd "$DIST" && shasum -a 256 "Kymiq-$VERSION.dmg" "Kymiq-$VERSION.zip" > SHA256SUMS.txt)
DMG_SHA="$(shasum -a 256 "$DIST/Kymiq-$VERSION.dmg" | cut -d' ' -f1)"
sed -e "s/@VERSION@/$VERSION/" -e "s/@SHA256@/$DMG_SHA/" \
    "$ROOT_DIR/packaging/homebrew/kymiq.rb.template" > "$ROOT_DIR/build/kymiq.rb"

echo ""
echo "Release files in $DIST:"
cat "$DIST/SHA256SUMS.txt"
echo "Homebrew cask: $ROOT_DIR/build/kymiq.rb"
