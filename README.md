# fix-contacts

Why Android stopped syncing contacts to Google, how to prove it in five minutes, and how to
free phone storage without losing a single file. Written so you can hand this folder to a
coding agent (Claude Code, Codex, …) and let it walk you through.

**Short version:** on some phones (seen on OnePlus, Android 13) the system marks storage as
*low* while you still have several GB free — the threshold was 9.77 GB on a 128 GB phone.
While that flag is up, Android runs **no sync jobs at all**: contacts, calendar, Chrome.
*Sync now* just spins. Free space above the threshold and every queued sync runs within a
minute.

## Use it

Requirements: a computer with `adb` (Android platform-tools), Python 3.10+ and bash; USB
debugging on the phone. macOS or Linux.

```bash
git clone <this repo> && cd fix-contacts
scripts/android/sync-diagnose.sh      # read-only: is storage blocking sync?
scripts/android/storage-report.sh     # read-only: where the space goes
```

Then follow:

1. [docs/diagnose-sync.md](docs/diagnose-sync.md) — symptom, cause, checks, fix.
2. [docs/free-storage-safely.md](docs/free-storage-safely.md) — verify backups by SHA-256,
   respect two-way sync folders, delete with a re-check right before each `rm`.
3. [docs/pitfalls.md](docs/pitfalls.md) — what went wrong along the way.

With a coding agent: open the folder and say *"my Android contacts stopped syncing, follow
AGENTS.md"*. [AGENTS.md](AGENTS.md) holds the step order and the safety rules.

## Scripts

| Script | Does | Changes anything? |
|---|---|---|
| `scripts/android/sync-diagnose.sh` | storage flag, thresholds, waiting sync jobs, last contacts sync, contacts waiting for upload | no |
| `scripts/android/storage-report.sh` | space by category, app, folder, year | no |
| `scripts/android/list-files.sh` | `size\|mtime\|path` list of a device folder | no |
| `scripts/host/list-files.sh` | same for a folder on the computer (cloud-only files are not downloaded) | no |
| `scripts/common/match-by-name-size.py` | pairs device files with backup files by name + size | no |
| `scripts/android/hash-files.sh` | SHA-256 of the paired device files | only a temporary list in `/data/local/tmp`, removed at the end |
| `scripts/host/hash-files.sh` | SHA-256 of the paired backup files | no |
| `scripts/common/make-delete-list.py` | keeps only content-equal files inside one allowed folder | no |
| `scripts/android/delete-verified.sh` | deletes listed device files; re-hashes each first; asks "yes" | **deletes on the phone** |
| `scripts/host/delete-verified-duplicates.sh` | deletes one of two equal copies on the computer; re-hashes; asks "yes" | **deletes on the computer** |

Outputs and logs go to `./tmp/`, which git ignores.

## License

MIT — see [LICENSE](LICENSE). No warranty: read what a script deletes before you type "yes".
