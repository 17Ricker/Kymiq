#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

# --universal builds one binary for Apple Silicon and Intel (used for published releases).
UNIVERSAL=0
SWIFT_ARGS=()
for arg in "$@"; do
    if [[ "$arg" == "--universal" ]]; then UNIVERSAL=1; else SWIFT_ARGS+=("$arg"); fi
done

SDK_VERSION="$(xcrun --show-sdk-version)"
if [[ $UNIVERSAL -eq 1 ]]; then
    # One build per architecture, then lipo. A single `swift build --arch arm64 --arch x86_64`
    # switches to another build system that hands the -Xlinker flags to clang (Xcode 26.6).
    echo "==> Building Kymiq (release, universal arm64 + x86_64)..."
    SLICES=()
    for ARCH in arm64 x86_64; do
        swift build -c release --arch "$ARCH" --scratch-path "$ROOT_DIR/.build/$ARCH" \
            -Xlinker -platform_version -Xlinker macos -Xlinker 14.2 -Xlinker "$SDK_VERSION" \
            ${SWIFT_ARGS[@]+"${SWIFT_ARGS[@]}"}
        SLICES+=("$(swift build -c release --arch "$ARCH" --scratch-path "$ROOT_DIR/.build/$ARCH" --show-bin-path)/Kymiq")
    done
    BIN_PATH="$ROOT_DIR/.build/universal/Kymiq"
    mkdir -p "$(dirname "$BIN_PATH")"
    lipo -create "${SLICES[@]}" -output "$BIN_PATH"
else
    echo "==> Building Kymiq (release)..."
    swift build -c release \
        -Xlinker -platform_version -Xlinker macos -Xlinker 14.2 -Xlinker "$SDK_VERSION" \
        ${SWIFT_ARGS[@]+"${SWIFT_ARGS[@]}"}
    BIN_PATH="$ROOT_DIR/.build/release/Kymiq"
fi
if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: release binary not found at $BIN_PATH" >&2
    exit 1
fi

APP_DIR="$ROOT_DIR/build/Kymiq.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/Kymiq"
if ! vtool -show-build "$MACOS_DIR/Kymiq" | grep -q "sdk $SDK_VERSION"; then
    vtool -set-build-version macos 14.2 "$SDK_VERSION" -replace -output "$MACOS_DIR/Kymiq" "$MACOS_DIR/Kymiq"
fi
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
if [[ -f "$ROOT_DIR/Resources/AppIcon.icns" ]]; then
    cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi
printf 'APPL????' > "$CONTENTS_DIR/PkgInfo"

echo "==> Compiling localizations (en, it, es)..."
# String Catalogs -> <lang>.lproj/{Localizable,InfoPlist}.strings. English is the source language,
# so en.lproj only marks it as supported.
for catalog in "$ROOT_DIR/Resources/"*.xcstrings; do
    xcrun xcstringstool compile "$catalog" --output-directory "$RESOURCES_DIR"
done
mkdir -p "$RESOURCES_DIR/en.lproj"

# Hardened runtime blocks DYLD_INSERT_LIBRARIES and unsigned library loading, so no other
# program can run code inside Kymiq and borrow its "System Audio Recording" permission.
# It needs no Apple Developer account: it works with ad-hoc signing too.
echo "==> Ad-hoc signing $APP_DIR (hardened runtime)..."
codesign --force --options runtime --timestamp=none --sign - "$APP_DIR"
codesign --verify --strict "$APP_DIR"

echo ""
echo "Done! App bundle created at:"
echo "  $APP_DIR"
echo ""
echo "To launch Kymiq:"
echo "  open \"$APP_DIR\""
