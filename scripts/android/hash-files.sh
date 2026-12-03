#!/bin/bash
# Read-only. SHA-256 of the device files in a pairs list ("size|device|backup").
# Writes "OK|sha256|device path" or "BAD-…|…|device path" lines.
#
# Usage: scripts/android/hash-files.sh pairs.tsv device-hashes.txt
set -euo pipefail
. "$(dirname "$0")/lib.sh"
require_device || exit 2

PAIRS="${1:?usage: hash-files.sh <pairs.tsv> <out>}"
OUT="${2:?usage: hash-files.sh <pairs.tsv> <out>}"
REMOTE=/data/local/tmp/fix-contacts-hash-list.txt

LIST="$(mktemp)"
trap 'rm -f "$LIST"; adb shell rm -f "$REMOTE" >/dev/null 2>&1 || true' EXIT
cut -d'|' -f1,2 "$PAIRS" > "$LIST"
adb push "$LIST" "$REMOTE" >/dev/null 2>&1 || { echo "adb push failed" >&2; exit 2; }

# On the device: check the size, then hash. One line per input line, in input order.
adb shell "while IFS='|' read -r size path || [ -n \"\$path\" ]; do
  cur=\$(stat -c %s \"\$path\" 2>/dev/null)
  if [ \"\$cur\" != \"\$size\" ]; then echo \"BAD-SIZE|\$cur|\$path\"; continue; fi
  h=\$(sha256sum \"\$path\" 2>/dev/null | cut -d' ' -f1)
  if [ \${#h} -eq 64 ]; then echo \"OK|\$h|\$path\"; else echo \"BAD-READ||\$path\"; fi
done < $REMOTE" | tr -d '\r' > "$OUT"

echo "OK: $(grep -c '^OK|' "$OUT" || true)  BAD: $(grep -c '^BAD' "$OUT" || true)  lines in: $(grep -c . "$PAIRS")  -> $OUT"
