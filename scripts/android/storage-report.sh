#!/bin/bash
# Read-only. Where the space on the device goes: storage categories, the biggest apps,
# the biggest folders in shared storage (/sdcard), and photos per year in DCIM/Camera.
#
# Usage: scripts/android/storage-report.sh
set -euo pipefail
. "$(dirname "$0")/lib.sh"
require_device || exit 2

OUT="./tmp/storage-report-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"
adb shell dumpsys diskstats > "$OUT/diskstats.txt"

echo "== Free space"
adb shell df -h /data | tr -d '\r'
echo
echo "== Categories and biggest apps (app + data)"
python3 -I - "$OUT/diskstats.txt" <<'PY'
import json, re, sys
text = open(sys.argv[1], encoding="utf-8", errors="replace").read()
G = 1024 ** 3
for key in ("App Size", "App Data Size", "App Cache Size", "Photos Size", "Videos Size", "Audio Size", "Downloads Size", "Other Size"):
    m = re.search(rf"^{key}: (\d+)$", text, re.M)
    if m:
        print(f"  {key:16} {int(m.group(1)) / G:6.2f} GB")
def arr(name):
    m = re.search(rf"^{re.escape(name)}: (\[.*\])$", text, re.M)
    return json.loads(m.group(1)) if m else []
rows = sorted(zip(arr("Package Names"), arr("App Sizes"), arr("App Data Sizes"), arr("Cache Sizes")), key=lambda r: -(r[1] + r[2]))
print()
for name, app, data, cache in rows[:15]:
    print(f"  {(app + data) / G:5.2f} GB  (cache {cache / G:4.2f})  {name}")
PY
echo
echo "== Biggest folders in /sdcard (two levels)"
adb shell 'cd /sdcard && du -k -d 2 . 2>/dev/null | sort -rn | head -n 25' | tr -d '\r' \
  | awk -F'\t' '{ printf "  %6.2f GB  %s\n", $1 / 1048576, $2 }'
echo
echo "== DCIM/Camera files per year (from the file name)"
adb shell 'ls /sdcard/DCIM/Camera 2>/dev/null' | tr -d '\r' \
  | sed -nE 's/^[A-Z]*_?((19|20)[0-9]{2}).*/\1/p' | sort | uniq -c | awk '{ printf "  %s: %s files\n", $2, $1 }'
echo
echo "Raw data: $OUT"
