#!/system/bin/sh
# Runs ON THE DEVICE (pushed by delete-verified.sh). Do not run it on the computer.
#
# Input lines "sha256|path". Right before each rm it hashes the device file again and
# deletes only on an exact match. A line outside the allowed folder or with a malformed
# hash counts as invalid. Exit status is non-zero when anything was skipped or failed.
# Usage on the device: sh delete-verified.device.sh <list> <allowed folder ending with />
LIST="$1"
ALLOWED="$2"
[ -s "$LIST" ] || { echo "No list: $LIST"; exit 2; }
case "$ALLOWED" in /*/) ;; *) echo "Allowed folder must be absolute and end with /"; exit 2;; esac
# Canonical form of the allowed folder: /sdcard itself is a symlink on most phones.
REAL_ALLOWED="$(readlink -f "$ALLOWED")/"
[ "$REAL_ALLOWED" != "/" ] || { echo "Allowed folder does not exist: $ALLOWED"; exit 2; }

deleted=0; skipped=0; failed=0; invalid=0; lines=0
while IFS='|' read -r want path || [ -n "$want$path" ]; do
  lines=$((lines + 1))
  case "$path" in
    */../*|*/./*) echo "INVALID line $lines (relative segment)"; invalid=$((invalid + 1)); continue ;;
    "$ALLOWED"*) ;;
    *) echo "INVALID line $lines (outside $ALLOWED)"; invalid=$((invalid + 1)); continue ;;
  esac
  # A symlink could point outside the allowed folder; delete only real files inside it.
  if [ -L "$path" ]; then echo "INVALID line $lines (symlink)"; invalid=$((invalid + 1)); continue; fi
  case "$(readlink -f "$path")" in
    "$REAL_ALLOWED"*) ;;
    *) echo "INVALID line $lines (resolves outside $ALLOWED)"; invalid=$((invalid + 1)); continue ;;
  esac
  if [ ${#want} -ne 64 ]; then echo "INVALID hash, line $lines"; invalid=$((invalid + 1)); continue; fi
  got=$(sha256sum "$path" 2>/dev/null | cut -d' ' -f1)
  if [ -z "$got" ] || [ "$got" != "$want" ]; then
    echo "SKIPPED (changed or missing): $path"; skipped=$((skipped + 1)); continue
  fi
  if rm -- "$path"; then deleted=$((deleted + 1)); else echo "FAILED: $path"; failed=$((failed + 1)); fi
done < "$LIST"
echo "lines=$lines deleted=$deleted skipped=$skipped failed=$failed invalid=$invalid"
[ "$skipped" -eq 0 ] && [ "$failed" -eq 0 ] && [ "$invalid" -eq 0 ]
