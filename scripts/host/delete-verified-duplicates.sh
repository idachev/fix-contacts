#!/bin/bash
# DELETES files on this computer: one copy of a file that exists twice.
#
# Input lines "size|path to delete|path to keep". Step 1 only reads: it compares the size
# and SHA-256 of both copies and refuses two paths that are the same file. Step 2 shows the
# count, total size and folders, asks for "yes", then hashes both copies again right before
# each rm and deletes only when both hashes still equal the step-1 hash.
#
# Typical use: a folder synced TWO-WAY with the phone (for example Dropbox/mobile/Music via
# Dropsync). Deleting the copy in that folder makes the sync app delete it on the phone too,
# while the copy you keep (for example Dropbox/media/...) stays.
#
# Exit status: 0 only when every line was content-equal and deleted.
#
# Usage: scripts/host/delete-verified-duplicates.sh list.tsv [report-dir]
set -uo pipefail

LIST="${1:?usage: delete-verified-duplicates.sh <list.tsv> [report-dir]}"
[ -s "$LIST" ] || { echo "Empty or missing list: $LIST" >&2; exit 2; }
DIR="${2:-./tmp/duplicates-$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$DIR" || exit 2
OK_LIST="$DIR/verified.txt"
REPORT="$DIR/report.txt"
if stat -f '%z' / >/dev/null 2>&1; then SIZE=(stat -f '%z'); ID=(stat -L -f '%d:%i'); else SIZE=(stat -c '%s'); ID=(stat -L -c '%d:%i'); fi
if command -v sha256sum >/dev/null; then SHA=(sha256sum); else SHA=(shasum -a 256); fi
sha() { "${SHA[@]}" "$1" 2>/dev/null | cut -d' ' -f1; }
# Two spellings of one path (./, .., symlink, hard link) are one file, not two copies.
same_file() { [ -L "$1" ] || [ -L "$2" ] || [ "$("${ID[@]}" "$1")" = "$("${ID[@]}" "$2")" ]; }

: > "$OK_LIST"
: > "$REPORT"
total=$(grep -c . "$LIST")
n=0
while IFS='|' read -r size del keep || [ -n "$keep" ]; do
  n=$((n + 1))
  printf '\rCheck %d/%d' "$n" "$total"
  if [ -z "$del" ] || [ -z "$keep" ]; then
    echo "BAD-LINE|$n" >> "$REPORT"; continue
  fi
  ds=$("${SIZE[@]}" "$del" 2>/dev/null || echo MISSING)
  ks=$("${SIZE[@]}" "$keep" 2>/dev/null || echo MISSING)
  if [ "$ds" != "$size" ] || [ "$ks" != "$size" ]; then
    echo "BAD-SIZE|delete=$ds|keep=$ks|want=$size|$del" >> "$REPORT"; continue
  fi
  if same_file "$del" "$keep"; then
    echo "BAD-SAME-FILE-OR-SYMLINK|$del" >> "$REPORT"; continue
  fi
  dh=$(sha "$del"); kh=$(sha "$keep")
  if [ ${#dh} -eq 64 ] && [ "$dh" = "$kh" ]; then
    echo "OK|$dh|$del" >> "$REPORT"
    printf '%s|%s|%s|%s\n' "$dh" "$size" "$del" "$keep" >> "$OK_LIST"
  else
    echo "BAD-HASH|$dh|$kh|$del" >> "$REPORT"
  fi
done < "$LIST"
echo
ok=$(grep -c '^OK|' "$REPORT"); bad=$(grep -c '^BAD' "$REPORT")
echo "Content-equal: $ok   Not equal, missing or invalid: $bad   Report: $REPORT"
[ "$bad" -gt 0 ] && grep '^BAD' "$REPORT"
[ "$ok" -eq 0 ] && exit 1

bytes=$(awk -F'|' '{ s += $2 } END { printf "%.2f", s / 1024 / 1024 / 1024 }' "$OK_LIST")
echo "Folders that lose files:"
awk -F'|' '{ sub(/\/[^\/]*$/, "", $3); print "  " $3 }' "$OK_LIST" | sort | uniq -c | sort -rn
printf 'Delete %d files, %s GB (the first path of each line)? Type "yes": ' "$ok" "$bytes"
read -r answer < /dev/tty
[ "$answer" = "yes" ] || { echo "Nothing deleted."; exit 1; }

deleted=0; skipped=0; failed=0; n=0
while IFS='|' read -r hash size del keep; do
  n=$((n + 1))
  printf '\rDelete %d/%d' "$n" "$ok"
  if same_file "$del" "$keep" || [ "$(sha "$del")" != "$hash" ] || [ "$(sha "$keep")" != "$hash" ]; then
    echo; echo "SKIPPED (changed or missing): $del"
    echo "SKIPPED|$del" >> "$REPORT"; skipped=$((skipped + 1)); continue
  fi
  if rm -- "$del"; then
    deleted=$((deleted + 1))
  else
    echo; echo "FAILED: $del"
    echo "RM-FAILED|$del" >> "$REPORT"; failed=$((failed + 1))
  fi
done < "$OK_LIST"
echo
echo "Deleted: $deleted   Skipped: $skipped   Failed: $failed   Not equal: $bad"
echo "DELETED|$deleted|SKIPPED|$skipped|FAILED|$failed|NOT-EQUAL|$bad" >> "$REPORT"
[ "$skipped" -eq 0 ] && [ "$failed" -eq 0 ] && [ "$bad" -eq 0 ]
