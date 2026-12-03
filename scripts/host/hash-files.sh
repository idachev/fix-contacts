#!/bin/bash
# Read-only. SHA-256 of the backup files in a pairs list ("size|device|backup").
# Writes "OK|sha256|device path" or "BAD-…|…|device path" lines, keyed by the device path
# so the result joins with scripts/android/hash-files.sh.
#
# Reading a cloud-only file (Dropbox, iCloud) makes the client download it first.
# macOS: run from Terminal.app with access to ~/Library/CloudStorage.
#
# Usage: scripts/host/hash-files.sh pairs.tsv backup-hashes.txt
set -uo pipefail

PAIRS="${1:?usage: hash-files.sh <pairs.tsv> <out>}"
OUT="${2:?usage: hash-files.sh <pairs.tsv> <out>}"
if stat -f '%z' / >/dev/null 2>&1; then SIZE=(stat -f '%z'); else SIZE=(stat -c '%s'); fi
if command -v sha256sum >/dev/null; then SHA=(sha256sum); else SHA=(shasum -a 256); fi

: > "$OUT" || exit 1
total=$(grep -c . "$PAIRS")
n=0
while IFS='|' read -r size device backup || [ -n "$backup" ]; do
  n=$((n + 1))
  printf '\r%d/%d' "$n" "$total" >&2
  cur=$("${SIZE[@]}" "$backup" 2>/dev/null || echo MISSING)
  if [ "$cur" != "$size" ]; then
    line="BAD-SIZE|$cur|$device"
  else
    h=$("${SHA[@]}" "$backup" 2>/dev/null | cut -d' ' -f1)
    if [ ${#h} -eq 64 ]; then line="OK|$h|$device"; else line="BAD-READ||$device"; fi
  fi
  echo "$line" >> "$OUT" || { echo "cannot write $OUT" >&2; exit 1; }
done < "$PAIRS"
echo >&2
echo "OK: $(grep -c '^OK|' "$OUT")  BAD: $(grep -c '^BAD' "$OUT")  lines in: $total  -> $OUT"
