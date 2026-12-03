# Free storage on the phone without losing anything

The rule: **delete a file on the phone only after its backup copy is proven equal by
content (SHA-256), and only from a folder that is not synced two-way.**

## 1. See where the space goes

```bash
scripts/android/storage-report.sh
```

Typical big items: camera photos and videos, audiobooks/music, messenger media
(Viber, WhatsApp, Telegram), app caches, old backup files.

Cheap and safe first: app caches (Settings → Storage → apps), messenger media from the
messenger's own settings.

## 2. Know how each folder is backed up

For every folder you want to clean, find out where its copy lives and **how it syncs**:

| Sync mode | Delete on the phone | Use |
|---|---|---|
| Upload only (phone → cloud) | Cloud copy stays | `scripts/android/delete-verified.sh` |
| Two-way | Cloud copy is deleted too | Delete the *extra* copy on the computer side with `scripts/host/delete-verified-duplicates.sh`, keeping another verified copy elsewhere |
| Download only (cloud → phone) | The app downloads it again | Remove it in the cloud instead |
| No sync | Nothing else has it | Copy it first |

Read the mode from the sync app's own screen (Dropsync: *Synced folders*; FolderSync:
*Folder pairs*; Syncthing: folder type). A leftover marker file (Dropsync: `.ttxfolder`) only
says the folder was synced once; it does not tell the mode.

Proof that a folder is upload-only, from the data: after you delete files on the phone and the
sync app ran, the cloud copies are still there (`scripts/host/list-files.sh` again).

## 3. Verify, then delete

Photos in `DCIM/Camera` backed up upload-only to `Dropbox/mobile/DCIM` (adjust paths):

```bash
mkdir -p tmp
# Listings (read-only)
scripts/android/list-files.sh /sdcard/DCIM > tmp/device.tsv
scripts/host/list-files.sh ~/Library/CloudStorage/Dropbox/mobile/DCIM > tmp/backup.tsv

# Pair by name + size, e.g. one year, no burst subfolders
python3 scripts/common/match-by-name-size.py tmp/device.tsv tmp/backup.tsv tmp/pairs.tsv \
    --name-regex '^(IMG|VID)_?2023' --device-prefix /sdcard/DCIM/Camera/ --no-subfolders

# SHA-256 on both sides (read-only; the backup side may download cloud-only files)
scripts/android/hash-files.sh tmp/pairs.tsv tmp/device-hashes.txt
scripts/host/hash-files.sh tmp/pairs.tsv tmp/backup-hashes.txt

# Keep only content-equal files inside the allowed folder
python3 scripts/common/make-delete-list.py tmp/pairs.tsv tmp/device-hashes.txt \
    tmp/backup-hashes.txt tmp/delete-list.txt --allowed-prefix /sdcard/DCIM/Camera/

# Delete: asks "yes", re-hashes each file on the phone right before rm.
# Run it right after hashing: from the phone the backup copy cannot be checked again.
scripts/android/delete-verified.sh tmp/delete-list.txt /sdcard/DCIM/Camera/
```

A two-way folder (example: `Dropbox/mobile/Music` ↔ phone `Music`), where another copy
exists elsewhere (`Dropbox/media/...`): build a list `size|copy to delete|copy to keep` and run

```bash
scripts/host/delete-verified-duplicates.sh tmp/duplicates.tsv
```

It hashes both copies, asks "yes", hashes again right before each delete, and the sync app
then removes the file from the phone.

## 4. Extra checks we found worth it

- **Sample the second backup.** If photos are also in Google Photos, check a sample by
  opening items and reading the file name in the info panel (search by file name does not
  work on photos.google.com; browse the timeline by date). In our run 146 of 147 sampled
  originals were there; the last one existed only as an edited copy.
- **Name collisions.** Burst shots (`Cshot/…`), edited copies (`~2`) and files from other
  camera apps (`IMG_2025…`) have different names; pair them separately or leave them.
- **Files with no copy anywhere** (in our run: a whole year that predates the backup) — copy
  them before any cleanup.
- **Never `rm` from a list built hours ago without re-checking.** The scripts re-hash right
  before each delete for this reason.
