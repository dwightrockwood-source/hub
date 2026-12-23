#!/bin/zsh
# Build Hub (macOS menu bar app) with Sparkle 2.
#
# Usage:  ./build.sh            build and sign
#         ./build.sh --install  build, then copy Hub.app into /Applications
#
# Sparkle: uses Sparkle.framework if it is already cached, otherwise downloads the
# official Sparkle release from GitHub automatically (no manual setup needed).
# Signing: uses the "MemoScribe Signing" identity when it is available in your
# keychain (keeps macOS Accessibility permission across rebuilds); otherwise it
# falls back to ad-hoc signing so anyone can build from source.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="${HUB_BUILD_DIR:-$HERE/build}"
APP="$OUT/Hub.app"
SPARKLE_VERSION="${SPARKLE_VERSION:-2.11.0}"

# ---- Find (or download) Sparkle ----
find_sparkle() {
  for d in "${SPARKLE_DIR:-}" "$HERE/.sparkle" "$HOME/Library/Caches/hub-build/sparkle" "$HOME/Library/Caches/recap-build/sparkle"; do
    if [ -n "$d" ] && [ -d "$d/Sparkle.framework" ]; then echo "$d"; return 0; fi
  done
  return 1
}
if ! SPARKLE="$(find_sparkle)"; then
  SPARKLE="$HERE/.sparkle"
  echo "Downloading Sparkle $SPARKLE_VERSION..."
  mkdir -p "$SPARKLE"
  curl -fsSL "https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE_VERSION/Sparkle-$SPARKLE_VERSION.tar.xz" \
    | tar -xJ -C "$SPARKLE"
fi
[ -d "$SPARKLE/Sparkle.framework" ] || { echo "Sparkle.framework not found in $SPARKLE"; exit 1; }

# ---- Compile ----
mkdir -p "$OUT"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks"

swiftc -O -swift-version 5 -target arm64-apple-macos13.0 -parse-as-library \
  -o "$APP/Contents/MacOS/Hub" "$HERE"/src/*.swift \
  -F "$SPARKLE" -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
  -framework Sparkle -framework SwiftUI -framework AppKit -framework ApplicationServices \
  -framework ServiceManagement -framework IOKit -framework CoreWLAN -framework CoreAudio -framework Network -framework Security

cp "$HERE/Info.plist" "$APP/Contents/Info.plist"
ditto "$SPARKLE/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
xattr -cr "$APP"

# ---- Sign ----
if [ -n "${HUB_SIGN_IDENTITY:-}" ]; then
  SIGN_NAME="$HUB_SIGN_IDENTITY"
elif security find-identity -v -p codesigning 2>/dev/null | grep -q '"MemoScribe Signing"'; then
  SIGN_NAME="MemoScribe Signing"
else
  SIGN_NAME="-"
fi

if [ "$SIGN_NAME" = "-" ]; then
  echo "Signing ad-hoc (no stable signing identity found)."
  codesign --force --deep --sign - "$APP"
else
  echo "Signing with \"$SIGN_NAME\"."
  SIGN=(--force --options runtime --timestamp=none -s "$SIGN_NAME")
  SF="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
  for x in "$SF/XPCServices/"*.xpc "$SF/Updater.app" "$SF/Autoupdate"; do
    [ -e "$x" ] && codesign "${SIGN[@]}" "$x"
  done
  codesign "${SIGN[@]}" "$APP/Contents/Frameworks/Sparkle.framework"
  codesign "${SIGN[@]}" --entitlements "$HERE/signing_entitlements.plist" "$APP"
fi

codesign --verify --deep --strict "$APP" && echo "BUILT $APP"
codesign -dvv "$APP" 2>&1 | grep "^Authority" || true

if [ "${1:-}" = "--install" ]; then
  rm -rf /Applications/Hub.app
  ditto "$APP" /Applications/Hub.app
  echo "INSTALLED /Applications/Hub.app"
fi
