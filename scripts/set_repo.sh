#!/bin/bash
# Fills in your GitHub address everywhere it is needed (README download links and install.sh).
#   scripts/set_repo.sh yourname/satchel
set -euo pipefail
NEW="${1:-}"
case "$NEW" in */*) ;; *) echo "Usage: scripts/set_repo.sh yourname/satchel" >&2; exit 1 ;; esac
cd "$(dirname "$0")/.."
FILES=$(grep -rl "YOURNAME/satchel" --exclude-dir=.git --exclude=set_repo.sh . || true)
[ -n "$FILES" ] || { echo "Nothing to change. It looks like this was already done."; exit 0; }
for f in $FILES; do
  sed -i.bak "s#YOURNAME/satchel#$NEW#g" "$f" && rm -f "$f.bak"
  echo "updated $f"
done
