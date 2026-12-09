#!/bin/bash
# Copies the app images the promo uses into promo/assets/img/ (generated, not in git).
# Sources: the README screenshots in docs/media/en/ and the app icon. Usage: promo/build-assets.sh
set -euo pipefail
cd "$(dirname "$0")/.."

img="promo/assets/img"
rm -rf "$img" && mkdir -p "$img"
cp docs/media/en/menu-bar-panel.png docs/media/en/advanced-window.png "$img/"
sips -Z 512 Resources/AppIcon-1024.png --out "$img/icon.png" > /dev/null
echo "Images ready in $img"
