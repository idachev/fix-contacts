#!/bin/bash
# Read-only. SHA-256 (or SHA-512 with HASH_ALGO=512) of the backup files in a pairs list
# ("size|device|backup"). Writes "OK|hash|device path" or "BAD-…|…|device path" lines, keyed
# by the device path so the result joins with scripts/android/hash-files.sh, which is SHA-256
# only: use HASH_ALGO=512 only when both sides are hashed on this computer.
#
# Reading a cloud-only file (Dropbox, iCloud) makes the client download it first.
# macOS: run from Terminal.app with access to ~/Library/CloudStorage.
#
# Usage: [HASH_ALGO=512] scripts/host/hash-files.sh pairs.tsv backup-hashes.txt
set -uo pipefail
# shellcheck source=scripts/host/lib.sh
. "$(dirname "$0")/lib.sh"

PAIRS="${1:?usage: hash-files.sh <pairs.tsv> <out>}"
OUT="${2:?usage: hash-files.sh <pairs.tsv> <out>}"
require_hash_algo || exit 2

# One result line for one backup file: size first, then the content hash.
hash_line() { # $1 expected size, $2 device path, $3 backup path
  local size h
  size=$(file_size "$3")
  [ "$size" = "$1" ] || { echo "BAD-SIZE|$size|$2"; return; }
  h=$(file_hash "$3")
  if is_hash "$h"; then echo "OK|$h|$2"; else echo "BAD-READ||$2"; fi
}

: > "$OUT" || exit 1
total=$(grep -c . "$PAIRS")
n=0
while IFS='|' read -r size device backup || [ -n "$backup" ]; do
  n=$((n + 1))
  printf '\r%d/%d' "$n" "$total" >&2
  hash_line "$size" "$device" "$backup" >> "$OUT" || { echo "cannot write $OUT" >&2; exit 1; }
done < "$PAIRS"
echo >&2
echo "OK: $(grep -c '^OK|' "$OUT")  BAD: $(grep -c '^BAD' "$OUT")  lines in: $total  -> $OUT"
