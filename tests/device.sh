#!/bin/bash
# Tests the adb scripts on a real phone, only inside a test folder it creates and removes:
# /sdcard/fix-contacts-test-<time>-<pid>. Needs one device over adb, unlocked.
# Usage: tests/device.sh        (exit 0 when every check passes)
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=scripts/android/lib.sh
. "$ROOT/scripts/android/lib.sh"
require_device || exit 2
T="$(mktemp -d)" && [ -d "$T" ] || { echo "cannot create a temp dir" >&2; exit 2; }
# A fresh folder per run; it is removed only if this run created it.
P="/sdcard/fix-contacts-test-$(date +%s)-$$"
CREATED=no
TEST_DELETE="$ROOT/scripts/android/.test-delete.sh"
cleanup() {
  rm -rf "$T" "$TEST_DELETE"
  [ "$CREATED" = yes ] && adb shell rm -rf "$P" >/dev/null 2>&1
}
trap cleanup EXIT
FAILS=0

check() { # $1 name, $2 expected, $3 actual
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected [$2], got [$3]"; FAILS=$((FAILS + 1)); fi
}

on_device() { adb shell "$1" | tr -d '\r'; }

prepare() {
  [ "$(on_device "[ -e $P ] && echo taken")" = taken ] && { echo "$P already exists" >&2; exit 2; }
  on_device "mkdir $P" && CREATED=yes
  [ "$CREATED" = yes ] || { echo "cannot create $P" >&2; exit 2; }
  on_device "mkdir -p $P/cam/sub $P/outside && printf aaa > $P/cam/IMG2023a.jpg && printf bbb > $P/cam/IMG2023b.jpg && printf ccc > $P/cam/sub/IMG2023c.jpg && printf ddd > $P/outside/IMG2023d.jpg"
  mkdir -p "$T/bak/cam/2023"
  printf aaa > "$T/bak/cam/2023/IMG2023a.jpg"; printf bbX > "$T/bak/cam/IMG2023b.jpg"
}

build_delete_list() {
  "$ROOT/scripts/android/list-files.sh" "$P" > "$T/dev.tsv"
  check "list-files sees 4 files" 4 "$(grep -c . "$T/dev.tsv")"
  "$ROOT/scripts/host/list-files.sh" "$T/bak" > "$T/bak.tsv"
  python3 -I "$ROOT/scripts/common/match-by-name-size.py" "$T/dev.tsv" "$T/bak.tsv" "$T/pairs.tsv" \
    --device-prefix "$P/cam/" --no-subfolders >/dev/null 2>&1
  "$ROOT/scripts/android/hash-files.sh" "$T/pairs.tsv" "$T/dev-h.txt" >/dev/null
  check "device hashes are OK" 2 "$(grep -c '^OK|' "$T/dev-h.txt")"
  "$ROOT/scripts/host/hash-files.sh" "$T/pairs.tsv" "$T/bak-h.txt" >/dev/null 2>&1
  python3 -I "$ROOT/scripts/common/make-delete-list.py" "$T/pairs.tsv" "$T/dev-h.txt" "$T/bak-h.txt" \
    "$T/del.txt" --allowed-prefix "$P/cam/" >/dev/null 2>&1
  check "one file is safe to delete" 1 "$(grep -c . "$T/del.txt")"
}

delete_with_traps() {
  local h rc
  h=$(printf ddd | shasum -a 256 | cut -d' ' -f1)
  printf '%s|%s\n' "$h" "$P/cam/../outside/IMG2023d.jpg" >> "$T/del.txt"
  printf '%s|%s\n' "$h" "$P/outside/IMG2023d.jpg" >> "$T/del.txt"
  sed 's#read -r answer < /dev/tty#answer=yes#' "$ROOT/scripts/android/delete-verified.sh" > "$TEST_DELETE"
  "$BASH" "$TEST_DELETE" "$T/del.txt" "$P/cam/" >/dev/null 2>&1; rc=$?
  rm -f "$TEST_DELETE"
  check "delete with invalid lines: exit non-zero" yes "$([ "$rc" -ne 0 ] && echo yes || echo no)"
  check "left on device: b, c, d" "IMG2023b.jpg IMG2023c.jpg IMG2023d.jpg" "$(on_device "find $P -type f" | xargs -n1 basename | sort | xargs)"
  check "no temp files left on device" 0 "$(on_device "ls /data/local/tmp" | grep -c fix-contacts)"
}

prepare
build_delete_list
delete_with_traps
echo "failures: $FAILS"
[ "$FAILS" -eq 0 ]
