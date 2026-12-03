#!/bin/bash
# Read-only. Lists every file under a folder on this computer as "size|mtime|path"
# (size in bytes, mtime in Unix seconds). Works with BSD (macOS) and GNU stat.
# It does not read file content, so cloud-only files (Dropbox, iCloud) are not downloaded.
#
# macOS: folders under ~/Library/CloudStorage need permission. If you get
# "Operation not permitted", run it from Terminal.app with Full Disk Access.
#
# Usage: scripts/host/list-files.sh ~/Library/CloudStorage/Dropbox/mobile > backup.tsv
set -euo pipefail

DIR="${1:?usage: list-files.sh <folder>}"
if stat -f '%z' / >/dev/null 2>&1; then FMT=(-f '%z|%m|%N'); else FMT=(-c '%s|%Y|%n'); fi

find "$DIR" -type f -print0 | while IFS= read -r -d '' path; do
  case "$path" in
    *"|"*|*$'\n'*) echo "skipped (\"|\" or newline in path): $path" >&2 ;;
    *) stat "${FMT[@]}" "$path" ;;
  esac
done
