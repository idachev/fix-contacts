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
HERE="$(dirname "$0")"
# shellcheck source=scripts/android/lib.sh
. "$HERE/lib.sh"
REPORT=(python3 -I "$HERE/../common/sync_report.py")

save_dumps() {
  adb shell dumpsys content > "$OUT/dumpsys-content.txt"
  adb shell dumpsys jobscheduler > "$OUT/dumpsys-jobscheduler.txt"
  adb shell dumpsys devicestoragemonitor > "$OUT/dumpsys-devicestoragemonitor.txt"
  adb shell df -h /data > "$OUT/df-data.txt"
  adb shell content query --uri content://com.android.contacts/raw_contacts \
    --projection account_name:account_type:dirty:sourceid --where "\"deleted=0\"" > "$OUT/raw-contacts.txt"
}

prop() { adb shell getprop "$1" | tr -d '\r'; }

print_device_and_storage() {
  echo "== Device: $(prop ro.product.manufacturer) $(prop ro.product.model), Android $(prop ro.build.version.release)"
  echo
  echo "== Sync manager"
  grep -E "^(Storage low|Battery saver|Auto sync|Data connected|Active Syncs|Pending Syncs)" "$OUT/dumpsys-content.txt" || true
  echo
  echo "== Free space on /data"
  cat "$OUT/df-data.txt"
  echo
  echo "== Storage monitor (OEM thresholds: free space below the low threshold blocks every sync)"
  grep -i -E "free|threshold|lowflag|low=|isLow|full" "$OUT/dumpsys-devicestoragemonitor.txt" | head -n 12 || true
}

print_sync_state() {
  echo
  echo "== Unsatisfied constraints of SyncManager jobs (count)"
  "${REPORT[@]}" constraints "$OUT/dumpsys-jobscheduler.txt"
  echo
  echo "== Last contacts sync per Google account"
  "${REPORT[@]}" last-sync "$OUT/dumpsys-content.txt"
  echo
  echo "== Raw contacts per Google account: total / waiting for upload (dirty=1) / never uploaded (no sourceid)"
  echo "   (raw rows on the phone; contacts.google.com counts merged people, so totals can differ)"
  "${REPORT[@]}" raw-contacts "$OUT/raw-contacts.txt"
}

main() {
  require_device || exit 2
  OUT="./tmp/sync-diagnose-$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$OUT"
  save_dumps
  print_device_and_storage
  print_sync_state
  echo
  echo "Full dumps: $OUT"
}

main "$@"
