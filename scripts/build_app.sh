#!/bin/bash
# Builds Satchel.app from the Swift sources, signs it ad hoc and (optionally) packs a zip and a DMG.
#
#   scripts/build_app.sh                 build into ./build/Satchel.app
#   scripts/build_app.sh --package       also make build/Satchel-arm64.zip, a .sha256 file and build/Satchel-arm64.dmg
#   VERSION=1.2.0 scripts/build_app.sh --package
#
# Needs a Mac with Xcode or the Command Line Tools (swiftc). No admin password is needed.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${VERSION:-0.1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
OUT="$ROOT/build"
APP="$OUT/Satchel.app"
PACKAGE=0
[ "${1:-}" = "--package" ] && PACKAGE=1

die() { echo "Error: $*" >&2; exit 1; }
command -v swiftc >/dev/null 2>&1 || die "swiftc was not found. Install the Xcode Command Line Tools with: xcode-select --install"
[ "$(uname -m)" = "arm64" ] || echo "Note: this Mac is not Apple silicon. The app is built for Apple silicon (arm64) only." >&2

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "Compiling Satchel $VERSION ..."
swiftc -O -swift-version 5 -parse-as-library \
  -target arm64-apple-macos14.0 \
  -framework SwiftUI -framework AppKit \
  "$ROOT"/Sources/Satchel/*.swift \
  -o "$APP/Contents/MacOS/Satchel"

sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD_NUMBER/" "$ROOT/Resources/Info.plist" > "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
# Localization tables (English and Simplified Chinese), picked automatically from the macOS language
for lproj in "$ROOT"/Resources/*.lproj; do
  [ -d "$lproj" ] && cp -R "$lproj" "$APP/Contents/Resources/"
done
# the changelog travels inside the app so "What's new" works offline
[ -f "$ROOT/LICENSE" ] && cp "$ROOT/LICENSE" "$APP/Contents/Resources/LICENSE.txt"
[ -f "$ROOT/CHANGELOG.md" ] && cp "$ROOT/CHANGELOG.md" "$APP/Contents/Resources/CHANGELOG.md"

# The picture helper is built separately with xcodebuild (see ImageHelper/) and packed into Contents/Helpers.
# Without HELPER_DIR the app still builds; it just cannot draw with the built-in picture maker.
if [ -n "${HELPER_DIR:-}" ] && [ -x "$HELPER_DIR/satchel-draw" ]; then
  echo "Adding the picture helper from $HELPER_DIR ..."
  mkdir -p "$APP/Contents/Helpers"
  cp "$HELPER_DIR/satchel-draw" "$APP/Contents/Helpers/satchel-draw"
  for bundle in "$HELPER_DIR"/*.bundle; do
    [ -d "$bundle" ] && cp -R "$bundle" "$APP/Contents/Helpers/"
  done
  METALLIB="$(find "$HELPER_DIR" -name default.metallib | head -n 1)"
  [ -n "$METALLIB" ] && cp "$METALLIB" "$APP/Contents/Helpers/mlx.metallib"
  codesign --force --sign - "$APP/Contents/Helpers/satchel-draw"
  [ -f "$HELPER_DIR/THIRD_PARTY_LICENSES.txt" ] && cp "$HELPER_DIR/THIRD_PARTY_LICENSES.txt" "$APP/Contents/Resources/THIRD_PARTY_LICENSES.txt"
fi
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "Signing (ad hoc) ..."
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP" && echo "Signature OK"

if [ "$PACKAGE" = "1" ]; then
  ZIP="$OUT/Satchel-arm64.zip"
  DMG="$OUT/Satchel-arm64.dmg"
  rm -f "$ZIP" "$ZIP.sha256" "$DMG"
  echo "Packing zip ..."
  ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
  (cd "$OUT" && shasum -a 256 "Satchel-arm64.zip" > "Satchel-arm64.zip.sha256")
  echo "Packing disk image ..."
  BACKGROUND="$ROOT/Resources/dmg/background.png"
  if [ -f "$ROOT/Resources/dmg/background@2x.png" ] && command -v tiffutil >/dev/null 2>&1; then
    # one picture that is sharp on both normal and Retina screens
    tiffutil -cathidpicheck "$ROOT/Resources/dmg/background.png" "$ROOT/Resources/dmg/background@2x.png" -out "$OUT/dmg-background.tiff" >/dev/null 2>&1 \
      && BACKGROUND="$OUT/dmg-background.tiff"
  fi
  if command -v dmgbuild >/dev/null 2>&1 && [ -f "$ROOT/Resources/dmg/settings.py" ] \
     && dmgbuild -s "$ROOT/Resources/dmg/settings.py" -D app="$APP" -D background="$BACKGROUND" "Satchel" "$DMG" >/dev/null; then
    echo "Disk image made with a background and icon layout"
  else
    echo "dmgbuild is not available, making a plain disk image"
    rm -f "$DMG"
    STAGE="$(mktemp -d)"
    cp -R "$APP" "$STAGE/"
    ln -s /Applications "$STAGE/Applications"
    hdiutil create -volname "Satchel" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
    rm -rf "$STAGE"
  fi
  ls -lh "$ZIP" "$DMG"
fi

echo "Done: $APP"
