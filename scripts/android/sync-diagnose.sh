#!/bin/bash
# Read-only. Explains why Android account sync (contacts, calendar, ...) does not run.
#
# Prints the storage-low flag, the OEM storage thresholds, the pending and active syncs,
# how many sync jobs wait on each unsatisfied JobScheduler constraint, the last contacts
# sync per Google account, and how many contacts wait for upload. Full dumps are saved
# under ./tmp/sync-diagnose-<timestamp>/ for a closer look.
#
# Usage: scripts/android/sync-diagnose.sh            (one device connected over adb)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
require_device || exit 2

OUT="./tmp/sync-diagnose-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"
adb shell dumpsys content > "$OUT/dumpsys-content.txt"
adb shell dumpsys jobscheduler > "$OUT/dumpsys-jobscheduler.txt"
adb shell dumpsys devicestoragemonitor > "$OUT/dumpsys-devicestoragemonitor.txt"
adb shell df -h /data > "$OUT/df-data.txt"

echo "== Device: $(adb shell getprop ro.product.manufacturer | tr -d '\r') $(adb shell getprop ro.product.model | tr -d '\r'), Android $(adb shell getprop ro.build.version.release | tr -d '\r')"
echo
echo "== Sync manager"
grep -E "^(Storage low|Battery saver|Auto sync|Data connected|Active Syncs|Pending Syncs)" "$OUT/dumpsys-content.txt" || true
echo
echo "== Free space on /data"
cat "$OUT/df-data.txt"
echo
echo "== Storage monitor (OEM thresholds: free space below the low threshold blocks every sync)"
grep -i -E "free|threshold|lowflag|low=|isLow|full" "$OUT/dumpsys-devicestoragemonitor.txt" | head -n 12 || true
echo
echo "== Unsatisfied constraints of SyncManager jobs (count)"
python3 -I - "$OUT/dumpsys-jobscheduler.txt" <<'PY'
import collections, re, sys
text = open(sys.argv[1], encoding="utf-8", errors="replace").read()
counts = collections.Counter()
for block in re.split(r"\n  JOB #", text):
    if "SyncManagerJob=true" not in block:
        continue
    m = re.search(r"Unsatisfied constraints: ([A-Z_ ]+)", block)
    for c in (m.group(1).split() if m else ["(none: job can run)"]):
        counts[c] += 1
for c, n in counts.most_common():
    print(f"  {n:5d}  {c}")
if counts.get("STORAGE_NOT_LOW"):
    print("  -> Sync jobs wait for free storage. Free space above the low threshold shown above.")
PY
echo
echo "== Last contacts sync per Google account"
python3 -I - "$OUT/dumpsys-content.txt" <<'PY'
import re, sys
lines = open(sys.argv[1], encoding="utf-8", errors="replace").read().splitlines()
account = None
for i, line in enumerate(lines):
    m = re.match(r"^Account (\S+) u\d+ com\.google$", line)
    if m:
        account = m.group(1)
    elif account and line.startswith("com.android.contacts "):
        result = " ".join(line.split()[-2:])
        when = re.search(r"\d{4}-\d\d-\d\d \d\d:\d\d:\d\d", lines[i + 1] if i + 1 < len(lines) else "")
        print(f"  {account}: last {result} at {when.group(0) if when else 'unknown'}")
        account = None
PY
echo
echo "== Raw contacts per Google account: total / waiting for upload (dirty=1) / never uploaded (no sourceid)"
echo "   (raw rows on the phone; contacts.google.com counts merged people, so totals can differ)"
adb shell content query --uri content://com.android.contacts/raw_contacts \
  --projection account_name:account_type:dirty:sourceid --where "\"deleted=0\"" > "$OUT/raw-contacts.txt"
python3 -I - "$OUT/raw-contacts.txt" <<'PY'
import collections, re, sys
rows = collections.defaultdict(lambda: [0, 0, 0])
for line in open(sys.argv[1], encoding="utf-8", errors="replace"):
    m = re.search(r"account_name=(.*), account_type=(.*), dirty=(\d), sourceid=(.*)$", line.strip())
    if not m or m.group(2) != "com.google":
        continue
    r = rows[m.group(1)]
    r[0] += 1
    r[1] += m.group(3) == "1"
    r[2] += m.group(4) in ("NULL", "")
for account, (total, dirty, nosrc) in sorted(rows.items()):
    print(f"  {account}: {total} / {dirty} / {nosrc}")
if not rows:
    print("  (no Google contacts found, or the query failed; see raw-contacts.txt)")
PY
echo
echo "Full dumps: $OUT"
