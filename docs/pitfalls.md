# Pitfalls we hit (so your agent does not)

## adb

- **The USB connection drops** (loose cable, the phone switching to *charging only*). An adb
  query then returns nothing, and a script that does not check can report "not found".
  Every script here calls `require_device` first; check exit codes of your own queries.
- `adb` is often not on `PATH` in non-interactive shells. `scripts/android/lib.sh` adds the
  usual SDK locations.
- `content query --sort "… LIMIT 10"` is not honoured by every provider; sort and cut on the
  computer instead.
- The phone must be unlocked for UI dumps (`uiautomator dump`) — that is how we read the
  sync app's folder modes without root.

## macOS

- `~/Library/CloudStorage` (Dropbox, Google Drive, OneDrive) answers `Operation not
  permitted` to processes without permission. Terminal apps embedded in other tools may
  never get it; run the host scripts from Terminal.app (or give it Full Disk Access).
- `stat` is BSD (`-f '%z'`), not GNU (`-c '%s'`); the host scripts handle both.
- zsh with `noclobber` refuses `>` onto an existing file ("file exists") — a regenerated list
  silently keeps its old content. Use `>|` or write files from a script.

## Data

- Matching by file name + size is a filter, not proof. Same size, different content happens
  (edited photos, re-encoded audio). Compare SHA-256 before deleting.
- A cloud-only file is downloaded when you hash it; budget time and disk for that.
- Contacts: `contact_last_updated_timestamp` changes on every sync touch, and a high
  `raw_contacts._id` only means "row created recently on this phone" (a sync download does
  that too). Neither means "edited by the user".
- The first sync after a long stall reconciles: deleted/merged web contacts disappear from
  the phone. Check the Google Contacts Trash before assuming data loss.

## Process

- Read the sync mode of each folder **on the sync app's screen** before deleting there.
- Ask the owner before every deletion batch; show counts and sizes first.
- Keep the logs (`tmp/`, git-ignored) until the backup is confirmed again after the delete.
