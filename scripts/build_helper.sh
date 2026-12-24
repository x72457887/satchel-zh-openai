#!/bin/bash
# Builds the picture helper (ImageHelper/) with xcodebuild. It needs a full Xcode (for the Metal shaders), which is
# why it is built on GitHub and shipped inside the app instead of being compiled on your Mac.
# Result: build/helper/Build/Products/Release  (satchel-draw and its resource bundles)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/ImageHelper"
mkdir -p "$ROOT/build"
SCHEME="$(xcodebuild -list | awk '/Schemes:/{f=1;next} f&&NF{print $1}' | grep -i -m1 'satchel-draw' || true)"
[ -n "$SCHEME" ] || SCHEME="$(xcodebuild -list | awk '/Schemes:/{f=1;next} f&&NF{print $1}' | grep -i -m1 'SatchelDraw' || true)"
echo "Building scheme: $SCHEME"
xcodebuild -scheme "$SCHEME" -configuration Release \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$ROOT/build/helper" \
  -skipPackagePluginValidation -skipMacroValidation \
  build 2>&1 | tee "$ROOT/build/xcodebuild.log" | tail -n 40
test -x "$ROOT/build/helper/Build/Products/Release/satchel-draw"
echo "Helper built: $ROOT/build/helper/Build/Products/Release/satchel-draw"

# Collect the licence texts of everything compiled into the helper, so they can travel inside the app.
OUTDIR="$ROOT/build/helper/Build/Products/Release"
LICENCES="$OUTDIR/THIRD_PARTY_LICENSES.txt"
{
  echo "Satchel's picture helper contains the open-source software below. Each licence text is reproduced as published."
  echo
  seen=""
  while IFS= read -r file; do
    sum="$(shasum -a 256 "$file" | cut -d' ' -f1)"
    case "$seen" in *"$sum"*) continue ;; esac
    seen="$seen $sum"
    echo "=============================================================================="
    echo "${file#"$ROOT/build/helper/SourcePackages/checkouts/"}"
    echo "=============================================================================="
    cat "$file"
    echo
  done < <(find "$ROOT/build/helper/SourcePackages/checkouts" -maxdepth 6 -type f \( -iname 'LICENSE' -o -iname 'LICENSE.md' -o -iname 'LICENSE.txt' -o -iname 'LICENCE' -o -iname 'COPYING' -o -iname 'NOTICE' -o -iname 'NOTICE.txt' \) \
             -not -path '*/Tests/*' -not -path '*/examples/*' -not -path '*/docs/*' | sort)
} > "$LICENCES"
echo "Collected $(grep -c '^=====' "$LICENCES") licence lines into $LICENCES"
