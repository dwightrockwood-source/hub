#!/bin/bash
# Builds a drag-to-install Hub.dmg from a built Hub.app.
# Usage: ./make_dmg.sh [path/to/Hub.app] [output.dmg]
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
APP="${1:-$HERE/build/Hub.app}"
OUT="${2:-$HERE/build/Hub.dmg}"
[ -d "$APP" ] || { echo "Hub.app not found at $APP. Run ./build.sh first."; exit 1; }
STAGE="$(mktemp -d)/stage"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/Hub.app"
ln -s /Applications "$STAGE/Applications"
rm -f "$OUT"
hdiutil create -volname "Hub" -srcfolder "$STAGE" -ov -format UDZO "$OUT" >/dev/null
rm -rf "$(dirname "$STAGE")"
echo "DMG READY: $OUT"
