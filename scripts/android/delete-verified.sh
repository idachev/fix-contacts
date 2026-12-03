#!/bin/bash
# DELETES files on the device. Input: the list from scripts/common/make-delete-list.py
# ("sha256|device path"). Every file is hashed again on the device right before rm and is
# deleted only when the hash still matches the backup copy. Asks for "yes" first.
#
# Before you run it: make sure the device folder is NOT synced two-way. With a two-way
# sync (Dropsync, Syncthing, FolderSync …) a delete on the device deletes the backup too.
#
# Usage: scripts/android/delete-verified.sh delete-list.txt /sdcard/DCIM/Camera/
set -euo pipefail
. "$(dirname "$0")/lib.sh"
require_device || exit 2

LIST="${1:?usage: delete-verified.sh <delete-list> <allowed device folder/>}"
ALLOWED="${2:?usage: delete-verified.sh <delete-list> <allowed device folder/>}"
REMOTE_LIST=/data/local/tmp/fix-contacts-delete-list.txt
REMOTE_SH=/data/local/tmp/fix-contacts-delete.sh
case "$ALLOWED" in *"'"*) echo "Folder name with a single quote is not supported." >&2; exit 2;; esac

[ -s "$LIST" ] || { echo "Empty or missing list: $LIST" >&2; exit 2; }
count=$(grep -c . "$LIST")
echo "The total size was printed by make-delete-list.py. Run this right after hashing:"
echo "the backup copies are not checked again from here."
printf 'Delete %s files under %s on the device? Type "yes": ' "$count" "$ALLOWED"
read -r answer < /dev/tty
[ "$answer" = "yes" ] || { echo "Nothing deleted."; exit 1; }

trap 'adb shell rm -f "$REMOTE_LIST" "$REMOTE_SH" >/dev/null 2>&1 || true' EXIT
adb push "$LIST" "$REMOTE_LIST" >/dev/null 2>&1 || { echo "adb push failed" >&2; exit 2; }
adb push "$(dirname "$0")/delete-verified.device.sh" "$REMOTE_SH" >/dev/null 2>&1 || { echo "adb push failed" >&2; exit 2; }
adb shell "sh $REMOTE_SH $REMOTE_LIST '$ALLOWED'" | tr -d '\r'
