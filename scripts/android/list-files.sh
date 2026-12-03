#!/bin/bash
# Read-only. Lists every file under a folder on the device as "size|mtime|path"
# (size in bytes, mtime in Unix seconds). Paths with "|" are skipped and reported, because
# the list format cannot carry them. A newline in a file name would split its line; such
# names are very rare on Android, and the later steps reject lines they cannot parse.
#
# Usage: scripts/android/list-files.sh /sdcard/DCIM > device-dcim.tsv
set -euo pipefail
. "$(dirname "$0")/lib.sh"
require_device || exit 2

DIR="${1:?usage: list-files.sh <device folder>}"
case "$DIR" in *"'"*) echo "Folder name with a single quote is not supported." >&2; exit 2;; esac

adb shell "find '$DIR' -type f -exec stat -c '%s|%Y|%n' {} +" | tr -d '\r' | while IFS= read -r line; do
  path="${line#*|*|}"
  case "$path" in
    *"|"*) echo "skipped (\"|\" in path): $path" >&2 ;;
    *) printf '%s\n' "$line" ;;
  esac
done
