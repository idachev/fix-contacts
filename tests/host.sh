#!/bin/bash
# Tests the host scripts on throwaway files in a temp dir. No phone, no cloud folder.
# Usage: tests/host.sh        (exit 0 when every check passes)
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)" && [ -d "$T" ] || { echo "cannot create a temp dir" >&2; exit 2; }
trap 'chmod -R u+w "$T"; rm -rf "$T"' EXIT
FAILS=0

check() { # $1 name, $2 expected, $3 actual
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected [$2], got [$3]"; FAILS=$((FAILS + 1)); fi
}

exists() { if [ -e "$1" ] || [ -L "$1" ]; then echo yes; else echo no; fi; }

# Runs delete-verified-duplicates.sh on list $1 with report dir $T/$2. The "yes" question is
# answered by $3; $4 (optional) is a command run at the question, between the two checks.
dedupe() {
  sed "s#read -r answer < /dev/tty#${4:-:}; answer=$3#" "$ROOT/scripts/host/delete-verified-duplicates.sh" > "$T/dedupe.sh"
  cp "$ROOT/scripts/host/lib.sh" "$T/lib.sh"
  "$BASH" "$T/dedupe.sh" "$1" "$T/$2" >/dev/null 2>&1 < /dev/null
  echo $?
}

report_has() { grep -c "^$2" "$T/$1/report.txt"; }

one_pair() { # $1 dir, $2 delete content, $3 keep content; writes $1/list
  mkdir -p "$T/$1"; printf '%s' "$2" > "$T/$1/del"; printf '%s' "$3" > "$T/$1/keep"
  printf '3|%s|%s\n' "$T/$1/del" "$T/$1/keep" > "$T/$1/list"
}

test_pipeline() {
  mkdir -p "$T/dev/Camera/sub" "$T/bak/Camera/2023"
  printf aaa > "$T/dev/Camera/IMG2023a.jpg"; printf aaa > "$T/bak/Camera/2023/IMG2023a.jpg"
  printf bbb > "$T/dev/Camera/IMG2023b.jpg"; printf bbX > "$T/bak/Camera/IMG2023b.jpg"
  printf ccc > "$T/dev/Camera/sub/IMG2023c.jpg"; printf ccc > "$T/bak/Camera/IMG2023c.jpg"
  "$ROOT/scripts/host/list-files.sh" "$T/dev" > "$T/dev.tsv"
  "$ROOT/scripts/host/list-files.sh" "$T/bak" > "$T/bak.tsv"
  python3 -I "$ROOT/scripts/common/match-by-name-size.py" "$T/dev.tsv" "$T/bak.tsv" "$T/pairs.tsv" \
    --device-prefix "$T/dev/Camera/" --no-subfolders >/dev/null 2>&1
  check "pairs: a and b, not the subfolder" 2 "$(grep -c . "$T/pairs.tsv")"
  "$ROOT/scripts/host/hash-files.sh" "$T/pairs.tsv" "$T/bak-h.txt" >/dev/null 2>&1
  check "backup hashes are OK" 2 "$(grep -c '^OK|' "$T/bak-h.txt")"
  cut -d'|' -f2 "$T/pairs.tsv" | while read -r p; do echo "OK|$(shasum -a 256 "$p" | cut -d' ' -f1)|$p"; done > "$T/dev-h.txt"
  python3 -I "$ROOT/scripts/common/make-delete-list.py" "$T/pairs.tsv" "$T/dev-h.txt" "$T/bak-h.txt" \
    "$T/del.txt" --allowed-prefix "$T/dev/Camera/" >/dev/null 2>&1
  check "delete list keeps only the equal file" "$T/dev/Camera/IMG2023a.jpg" "$(cut -d'|' -f2 "$T/del.txt")"
}

test_equal_copy_is_deleted() {
  one_pair eq abc abc
  check "equal copy: exit 0" 0 "$(dedupe "$T/eq/list" r-eq yes)"
  check "equal copy: deleted" no "$(exists "$T/eq/del")"
  check "equal copy: keep stays" yes "$(exists "$T/eq/keep")"
}

test_same_file_is_refused() { # $1 dir, $2 how the keep path is made from "only"
  local keep
  mkdir -p "$T/$1"; printf abc > "$T/$1/only"
  case "$2" in
    dot) keep="$T/$1/./only" ;;
    hardlink) ln "$T/$1/only" "$T/$1/keep"; keep="$T/$1/keep" ;;
    symlink) ln -s "$T/$1/only" "$T/$1/keep"; keep="$T/$1/keep" ;;
  esac
  printf '3|%s|%s\n' "$T/$1/only" "$keep" > "$T/$1/list"
  check "$2: exit 1" 1 "$(dedupe "$T/$1/list" "r-$1" yes)"
  check "$2: refused in step 1" 1 "$(report_has "r-$1" 'BAD-')"
  check "$2: nothing passed step 1" 0 "$(report_has "r-$1" 'OK|')"
  check "$2: file and keep path still there" "yes yes" "$(exists "$T/$1/only") $(exists "$keep")"
}

test_copy_changed_between_checks() {
  one_pair ch abc abc
  check "changed before delete: exit 1" 1 "$(dedupe "$T/ch/list" r-ch yes "printf xyz > $T/ch/keep")"
  check "changed before delete: SKIPPED in report" 1 "$(report_has r-ch 'SKIPPED|')"
  check "changed before delete: kept" yes "$(exists "$T/ch/del")"
}

test_rm_failure_is_reported() {
  mkdir -p "$T/ro/sub"; printf abc > "$T/ro/sub/del"; printf abc > "$T/ro/keep"; chmod 555 "$T/ro/sub"
  printf '3|%s|%s\n' "$T/ro/sub/del" "$T/ro/keep" > "$T/ro/list"
  check "rm fails: exit 1" 1 "$(dedupe "$T/ro/list" r-ro yes)"
  check "rm fails: RM-FAILED in report" 1 "$(report_has r-ro 'RM-FAILED|')"
}

test_other_outcomes() {
  one_pair df abc abd
  check "different content: exit 1" 1 "$(dedupe "$T/df/list" r-df yes)"
  check "different content: kept" yes "$(exists "$T/df/del")"
  one_pair no abc abc
  check "declined: exit 1" 1 "$(dedupe "$T/no/list" r-no no)"
  check "declined: kept" yes "$(exists "$T/no/del")"
  check "missing list: exit 2" 2 "$(dedupe "$T/none" r-none yes)"
}

test_sha512_mode() {
  one_pair s5 abc abc
  check "sha512: exit 0" 0 "$(HASH_ALGO=512 dedupe "$T/s5/list" r-s5 yes)"
  check "sha512: deleted" no "$(exists "$T/s5/del")"
  check "sha512: report holds the SHA-512" "$(printf abc | shasum -a 512 | cut -d' ' -f1)" \
    "$(cut -d'|' -f2 "$T/r-s5/report.txt" | head -n 1)"
  check "sha512: backup hashes are SHA-512" 128 \
    "$(HASH_ALGO=512 "$ROOT/scripts/host/hash-files.sh" "$T/pairs.tsv" "$T/bak-h5.txt" >/dev/null 2>&1; \
       grep '^OK|' "$T/bak-h5.txt" | head -n 1 | cut -d'|' -f2 | tr -d '\n' | wc -c | tr -d ' ')"
  one_pair s5bad abc abc
  check "unknown algorithm: exit 2" 2 "$(HASH_ALGO=md5 dedupe "$T/s5bad/list" r-s5bad yes)"
  check "unknown algorithm: kept" yes "$(exists "$T/s5bad/del")"
}

test_pipeline
test_sha512_mode
test_equal_copy_is_deleted
test_same_file_is_refused same-dot dot
test_same_file_is_refused same-hard hardlink
test_same_file_is_refused same-sym symlink
test_copy_changed_between_checks
test_rm_failure_is_reported
test_other_outcomes
echo "failures: $FAILS"
[ "$FAILS" -eq 0 ]
