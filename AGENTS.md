# Instructions for a coding agent

You are helping a person whose Android phone stopped syncing (usually contacts) to their
Google account, and who may need to free storage. Work in this order and keep the rules.

## Rules

1. **Read-only until the person agrees.** Diagnosis, listings and hashing change nothing.
   Before any deletion show what will be deleted (count, size, folder) and wait for a clear yes.
2. **No delete without a content-equal copy.** Name + size only pairs files. Delete a file
   only when its SHA-256 equals the backup copy's SHA-256, re-checked right before `rm`
   (the delete scripts do this).
3. **Know the sync mode of the folder first.** Read it from the sync app's own screen (ask
   the person, or dump the UI with `adb shell uiautomator dump` while they keep the app open).
   Never delete on the phone inside a two-way synced folder: it deletes the backup too.
4. **Files without any backup stay.** Offer to copy them first.
5. **Do not trust a silent empty result.** If adb lost the device, a query returns nothing.
   Check the connection (`adb get-state`) and exit codes before concluding "not found".
6. **Personal data stays local.** Contact names, numbers, account e-mails and file lists go
   to `tmp/` (git-ignored) and to the person — not into commits, issues or web requests.
7. Keep every log in `tmp/` with a timestamp in its name, and point the person to it.

## Steps

1. **Diagnose.** `scripts/android/sync-diagnose.sh`. If `Storage low: true` or many jobs
   wait on `STORAGE_NOT_LOW`, the fix is free space above the OEM low threshold it prints
   (see `docs/diagnose-sync.md`). Otherwise check the *Other causes* list there.
2. **Find space.** `scripts/android/storage-report.sh`. Propose the safe, cheap items first
   (app caches, messenger media from the app's own settings), then bigger folders that have
   backups.
3. **Map backups and sync modes** for each candidate folder (`docs/free-storage-safely.md` §2).
   On macOS the cloud folders under `~/Library/CloudStorage` may be unreadable from your
   shell; give the person the exact command to run in Terminal.app.
4. **Verify and delete** per folder with the pipeline in `docs/free-storage-safely.md` §3.
   Report counts of paired, equal, different and missing files before asking for the yes.
5. **Confirm the fix.** Run `sync-diagnose.sh` again: `Storage low: false`, a new last
   contacts sync, `0 / 0` raw contacts waiting and never uploaded. Ask the person to search
   contacts.google.com for a contact they added on the phone recently, and to look at its
   Trash for merged duplicates.

## Notes

- Commands for the person to run go in their own code block, one per block.
- Read `docs/pitfalls.md` before you start; it lists what broke last time.
- After changing a script, run the tests in README.md (`tests/device.sh` needs the phone).
