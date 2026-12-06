#!/bin/bash
# DELETES files on this computer: one copy of a file that exists twice.
#
# Input lines "size|path to delete|path to keep". Step 1 only reads: it compares the size
# and hash of both copies and refuses two paths that are the same file. Step 2 shows the
# count, total size and folders, asks for "yes", then hashes both copies again right before
# each rm and deletes only when both hashes still equal the step-1 hash.
#
# Typical use: a folder synced TWO-WAY with the phone (for example Dropbox/mobile/Music via
# Dropsync). Deleting the copy in that folder makes the sync app delete it on the phone too,
# while the copy you keep (for example Dropbox/media/...) stays.
#
# Exit status: 0 only when every line was content-equal and deleted; 1 when anything was
# not equal, skipped, failed or declined; 2 for a missing list or an unknown HASH_ALGO.
#
# The hash is SHA-256; set HASH_ALGO=512 for SHA-512. Any other value exits 2.
#
# Usage: [HASH_ALGO=512] scripts/host/delete-verified-duplicates.sh list.tsv [report-dir]
set -uo pipefail
# shellcheck source=scripts/host/lib.sh
. "$(dirname "$0")/lib.sh"

# Step-1 verdict for one line; on OK also appends it to $OK_LIST.
verify_line() { # $1 size, $2 path to delete, $3 path to keep
  local dh kh
  if [ -z "$2" ] || [ -z "$3" ]; then echo "BAD-LINE|$2"; return; fi
  if [ "$(file_size "$2")" != "$1" ] || [ "$(file_size "$3")" != "$1" ]; then
    echo "BAD-SIZE|delete=$(file_size "$2")|keep=$(file_size "$3")|want=$1|$2"; return
  fi
  if same_file "$2" "$3"; then echo "BAD-SAME-FILE-OR-SYMLINK|$2"; return; fi
  dh=$(file_hash "$2"); kh=$(file_hash "$3")
  if is_hash "$dh" && [ "$dh" = "$kh" ]; then
    echo "OK|$dh|$2"
    printf '%s|%s|%s|%s\n' "$dh" "$1" "$2" "$3" >> "$OK_LIST"
  else
    echo "BAD-HASH|$dh|$kh|$2"
  fi
}

verify_all() {
  local total n=0 size del keep
  total=$(grep -c . "$LIST")
  while IFS='|' read -r size del keep || [ -n "$keep" ]; do
    n=$((n + 1))
    printf '\rCheck %d/%d' "$n" "$total"
    verify_line "$size" "$del" "$keep" >> "$REPORT"
  done < "$LIST"
  echo
}

# Shows what would go and asks; returns non-zero unless the answer is "yes".
confirm_delete() {
  local bytes answer
  bytes=$(awk -F'|' '{ s += $2 } END { printf "%.2f", s / 1024 / 1024 / 1024 }' "$OK_LIST")
  echo "Folders that lose files:"
  awk -F'|' '{ sub(/\/[^\/]*$/, "", $3); print "  " $3 }' "$OK_LIST" | sort | uniq -c | sort -rn
  printf 'Delete %d files, %s GB (the first path of each line)? Type "yes": ' "$OK" "$bytes"
  read -r answer < /dev/tty
  [ "$answer" = "yes" ]
}

# Re-checks both copies right before rm; writes SKIPPED / RM-FAILED lines to the report.
delete_one() { # $1 step-1 hash, $2 path to delete, $3 path to keep
  if same_file "$2" "$3" || [ "$(file_hash "$2")" != "$1" ] || [ "$(file_hash "$3")" != "$1" ]; then
    printf '\nSKIPPED (changed or missing): %s\n' "$2"; echo "SKIPPED|$2" >> "$REPORT"; return 1
  fi
  rm -- "$2" && return 0
  printf '\nFAILED: %s\n' "$2"; echo "RM-FAILED|$2" >> "$REPORT"; return 2
}

delete_all() {
  local n=0 hash size del keep rc
  DELETED=0; SKIPPED=0; FAILED=0
  while IFS='|' read -r hash size del keep; do
    n=$((n + 1))
    printf '\rDelete %d/%d' "$n" "$OK"
    delete_one "$hash" "$del" "$keep"; rc=$?
    case $rc in 0) DELETED=$((DELETED + 1));; 1) SKIPPED=$((SKIPPED + 1));; *) FAILED=$((FAILED + 1));; esac
  done < "$OK_LIST"
  echo
}

main() {
  LIST="${1:?usage: delete-verified-duplicates.sh <list.tsv> [report-dir]}"
  require_hash_algo || exit 2
  [ -s "$LIST" ] || { echo "Empty or missing list: $LIST" >&2; exit 2; }
  local dir="${2:-./tmp/duplicates-$(date +%Y%m%d-%H%M%S)}"
  mkdir -p "$dir" || exit 2
  OK_LIST="$dir/verified.txt"; REPORT="$dir/report.txt"
  : > "$OK_LIST"; : > "$REPORT"

  verify_all
  OK=$(grep -c '^OK|' "$REPORT"); BAD=$(grep -c '^BAD' "$REPORT")
  echo "Content-equal: $OK   Not equal, missing or invalid: $BAD   Report: $REPORT"
  [ "$BAD" -gt 0 ] && grep '^BAD' "$REPORT"
  [ "$OK" -eq 0 ] && exit 1
  confirm_delete || { echo "Nothing deleted."; exit 1; }

  delete_all
  echo "Deleted: $DELETED   Skipped: $SKIPPED   Failed: $FAILED   Not equal: $BAD"
  echo "DELETED|$DELETED|SKIPPED|$SKIPPED|FAILED|$FAILED|NOT-EQUAL|$BAD" >> "$REPORT"
  [ "$SKIPPED" -eq 0 ] && [ "$FAILED" -eq 0 ] && [ "$BAD" -eq 0 ]
}

main "$@"
