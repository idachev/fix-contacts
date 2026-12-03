#!/bin/bash
# Read-only. Where the space on the device goes: storage categories, the biggest apps,
# the biggest folders in shared storage (/sdcard), and photos per year in DCIM/Camera.
#
# Usage: scripts/android/storage-report.sh
set -euo pipefail
HERE="$(dirname "$0")"
# shellcheck source=scripts/android/lib.sh
. "$HERE/lib.sh"

print_free_space() {
  echo "== Free space"
  adb shell df -h /data | tr -d '\r'
}

print_categories_and_apps() {
  echo
  echo "== Categories and biggest apps (app + data)"
  adb shell dumpsys diskstats > "$OUT/diskstats.txt"
  python3 -I "$HERE/../common/storage_report.py" "$OUT/diskstats.txt"
}

print_biggest_folders() {
  echo
  echo "== Biggest folders in /sdcard (two levels)"
  adb shell 'cd /sdcard && du -k -d 2 . 2>/dev/null | sort -rn | head -n 25' | tr -d '\r' \
    | awk -F'\t' '{ printf "  %6.2f GB  %s\n", $1 / 1048576, $2 }'
}

print_camera_years() {
  echo
  echo "== DCIM/Camera files per year (from the file name)"
  adb shell 'ls /sdcard/DCIM/Camera 2>/dev/null' | tr -d '\r' \
    | sed -nE 's/^[A-Z]*_?((19|20)[0-9]{2}).*/\1/p' | sort | uniq -c | awk '{ printf "  %s: %s files\n", $2, $1 }'
}

main() {
  require_device || exit 2
  OUT="./tmp/storage-report-$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$OUT"
  print_free_space
  print_categories_and_apps
  print_biggest_folders
  print_camera_years
  echo
  echo "Raw data: $OUT"
}

main "$@"
