# Android contacts (or any account) stopped syncing to Google

## Symptom

- Settings → Accounts → Google → *Sync now* spins and never finishes.
- *Last synced* shows a date weeks or months ago.
- Contacts added on the phone never appear on contacts.google.com.
- No error is shown anywhere. Often calendar, Chrome and other accounts stopped too.

## The cause we found

Android's `SyncManager` runs every sync as a JobScheduler job with the constraint
`STORAGE_NOT_LOW`. While the device reports *storage low*, every sync job waits — forever,
silently. Pressing *Sync now* only queues one more job.

Stock Android raises the storage-low flag at about 5% free, capped at 500 MB. Some OEM
builds use a much higher threshold. On a OnePlus phone (OxygenOS/ColorOS, Android 13,
128 GB) `dumpsys devicestoragemonitor` showed:

```
mDataFree=3.17GB  mTotalData=107.12GB
mMemLowThreshold=9.77GB  mMemFullThreshold=1.46GB
mDataLowFlag=true
```

So the phone needed almost **10 GB free** before any sync could run. 3 GB free looks like
plenty to a person, which is why "I freed some space and it still does not sync" is common.
939 sync jobs were waiting; the last contacts sync was 10 months old.

## How to check (5 minutes, read-only)

Needs `adb` (Android platform-tools), USB debugging on, the phone unlocked.

```bash
scripts/android/sync-diagnose.sh
```

Look at:

| Output | Meaning |
|---|---|
| `Storage low: true` in *Sync manager* | Syncs are blocked by storage. |
| `…LowFlag=true` and a *low threshold* in *Storage monitor* | The OEM threshold you must get above. |
| `STORAGE_NOT_LOW` with a big count in *Unsatisfied constraints* | Jobs wait for storage. |
| *Last contacts sync* far in the past | Confirms the account is stuck. |
| *waiting for upload (dirty=1)* > 0 | Contacts edited on the phone that Google does not have yet. |
| *never uploaded (no sourceid)* > 0 | Contacts created on the phone that Google has never seen. |

The same data by hand:

```bash
adb shell dumpsys content | head -n 20                 # Storage low, Pending Syncs
adb shell dumpsys devicestoragemonitor                 # OEM thresholds and flags
adb shell dumpsys jobscheduler | grep -c "Unsatisfied constraints: .*STORAGE_NOT_LOW"
adb shell df -h /data
```

## Fix

1. Free space until free storage is clearly above the low threshold (add a few GB margin).
   Do it safely: [free-storage-safely.md](free-storage-safely.md).
2. Within a minute the flag clears (`Storage low: false`) and the queued jobs start.
   Nothing else is needed; no reboot, no clearing *Contacts Storage* (that deletes local data).
3. Run `scripts/android/sync-diagnose.sh` again. Expect a new *last contacts sync* time with
   `SUCCESS`, and `0 / 0` for raw contacts waiting for upload and never uploaded.
4. Check contacts.google.com. The *Contacts* count in the sidebar is usually close to the raw
   contact count the script prints for that account (in our case they were equal), but it
   counts merged people, not raw rows, so a small difference alone is not an error. To be
   sure, search the web for a contact you added on the phone recently.

## After the first sync

- The first sync after months can reconcile a lot: contacts deleted or merged on the web
  disappear from the phone, and duplicates may get merged. Merged contacts land in
  contacts.google.com → *Trash* ("Merged with duplicate contact") and can be recovered for
  30 days. Look there if a contact seems missing.
- `contact_last_updated_timestamp` is touched by the sync itself, so "recently updated" on
  the phone right after a sync is not "recently edited by you".
- Keep free space above the threshold, or the sync stops again without a word.

## Other causes worth ruling out

These did not apply in our case but show up in the same symptom:

- Battery saver / background data restrictions for Google Play services.
- Google Contacts quota: 25,000 contacts or 20 MB of contact data (photos excluded); Trash
  and *Other contacts* count too.
- New contacts saved to the *Phone/Device* account instead of the Google account: they never
  sync. Check the account per contact, or `sync-diagnose.sh` counts per account.
