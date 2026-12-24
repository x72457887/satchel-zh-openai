#!/bin/bash
# Satchel one-line installer.
#
#   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/art-ship-it/satche/main/install.sh)"
#
# Optional: choose where Satchel goes (a folder on the Mac or a USB drive):
#   ... install.sh --to /Volumes/MyUSB
#
# It downloads the latest release, checks its checksum, unpacks Satchel.app and opens it.
# It never asks for an administrator password and does not touch anything outside the folder you choose.
set -euo pipefail

REPO="${SATCHEL_REPO:-art-ship-it/satchel}"
DEST="$HOME/Applications"
OPEN_AFTER=1

while [ $# -gt 0 ]; do
  case "$1" in
    --to) DEST="${2:-}"; shift 2 ;;
    --no-open) OPEN_AFTER=0; shift ;;
    -h|--help) echo "Usage: install.sh [--to FOLDER] [--no-open]"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

die() { echo "Error: $*" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || die "Satchel is a Mac app."
[ "$(uname -m)" = "arm64" ] || die "Satchel needs a Mac with Apple silicon (M1 or newer)."
MAJOR="$(sw_vers -productVersion | cut -d. -f1)"
[ "$MAJOR" -ge 14 ] || die "Satchel needs macOS 14 (Sonoma) or newer. This Mac has $(sw_vers -productVersion)."
case "$REPO" in YOURNAME/*) die "This copy of the installer has not been set up with a repository yet. Run scripts/set_repo.sh first." ;; esac
[ -n "$DEST" ] || die "--to needs a folder."

mkdir -p "$DEST" 2>/dev/null || die "Cannot create $DEST. Pick a folder you can write to."
[ -w "$DEST" ] || die "$DEST is not writable. Pick another folder, or for a USB drive make sure it is not read-only."

BASE="https://github.com/$REPO/releases/latest/download"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "Downloading Satchel ..."
curl -fL --progress-bar -o "$WORK/Satchel.zip" "$BASE/Satchel-arm64.zip" || die "Download failed. Check your internet connection and that a release exists at https://github.com/$REPO/releases"
if curl -fsSL -o "$WORK/Satchel.zip.sha256" "$BASE/Satchel-arm64.zip.sha256"; then
  WANT="$(awk '{print $1}' "$WORK/Satchel.zip.sha256")"
  HAVE="$(shasum -a 256 "$WORK/Satchel.zip" | awk '{print $1}')"
  [ "$WANT" = "$HAVE" ] || die "The download is damaged (checksum mismatch). Try again."
  echo "Checksum OK"
else
  echo "Note: no checksum file was published for this release, so the download was not verified." >&2
fi

echo "Unpacking ..."
ditto -x -k "$WORK/Satchel.zip" "$WORK/unpacked"
[ -d "$WORK/unpacked/Satchel.app" ] || die "The download did not contain Satchel.app."

TARGET="$DEST/Satchel.app"
if [ -d "$TARGET" ]; then
  echo "Replacing the existing Satchel.app (your Satchel Data folder is not touched) ..."
  rm -rf "$TARGET"
fi
ditto "$WORK/unpacked/Satchel.app" "$TARGET"
xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null || true

echo
echo "Satchel is installed at: $TARGET"
if [ "$OPEN_AFTER" = "1" ]; then
  open "$TARGET" || echo "Open it from Finder: $TARGET"
fi
