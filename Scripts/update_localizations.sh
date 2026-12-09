#!/usr/bin/env bash
# Re-extracts every user-facing string from the sources into Resources/Localizable.xcstrings.
# Run it after adding or changing UI text, then translate the new entries (Xcode can open the catalog).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

cd "$ROOT_DIR"
echo "==> Building with string extraction..."
xcodebuild build -quiet -scheme Kymiq -destination 'platform=macOS' \
    -derivedDataPath "$WORK_DIR/dd" SWIFT_EMIT_LOC_STRINGS=YES CODE_SIGNING_ALLOWED=NO

args=()
while IFS= read -r file; do
    args+=(--stringsdata "$file")
done < <(find "$WORK_DIR/dd" -name '*.stringsdata' -not -name 'ExtractedAppShortcutsMetadata*')

echo "==> Syncing Resources/Localizable.xcstrings..."
xcrun xcstringstool sync "$ROOT_DIR/Resources/Localizable.xcstrings" "${args[@]}"

python3 - "$ROOT_DIR/Resources/Localizable.xcstrings" <<'PY'
import json, sys
strings = json.load(open(sys.argv[1]))["strings"]
todo = [k for k, v in strings.items()
        if v.get("shouldTranslate", True)
        and not all(l in v.get("localizations", {}) for l in ("it", "es"))]
print(f"{len(strings)} keys, {len(todo)} still to translate")
for key in todo:
    print("  -", key)
PY
