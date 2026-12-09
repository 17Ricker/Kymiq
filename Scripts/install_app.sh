#!/usr/bin/env bash
# Builds Kymiq and installs it over the previous version in /Applications, so only one copy exists.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Kymiq"
BUILT_APP="$ROOT_DIR/build/$APP_NAME.app"
INSTALLED_APP="/Applications/$APP_NAME.app"

"$ROOT_DIR/Scripts/bundle_app.sh" "$@"

echo "==> Quitting every running $APP_NAME..."
if pgrep -x "$APP_NAME" >/dev/null; then
    pkill -TERM -x "$APP_NAME" || true
    for _ in $(seq 1 50); do
        pgrep -x "$APP_NAME" >/dev/null || break
        sleep 0.1
    done
    if pgrep -x "$APP_NAME" >/dev/null; then
        echo "Error: $APP_NAME is still running; quit it and retry." >&2
        exit 1
    fi
fi

echo "==> Replacing $INSTALLED_APP..."
STAGING="$(mktemp -d "/Applications/.$APP_NAME-install.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
ditto "$BUILT_APP" "$STAGING/$APP_NAME.app"
rm -rf "$INSTALLED_APP"
mv "$STAGING/$APP_NAME.app" "$INSTALLED_APP"

# A second launchable copy in build/ lets Spotlight/Launchpad start two instances at once.
rm -rf "$BUILT_APP"

echo "==> Launching $INSTALLED_APP"
open "$INSTALLED_APP"
echo "Done. Installed version: $(stat -f '%Sm' "$INSTALLED_APP/Contents/MacOS/$APP_NAME")"
