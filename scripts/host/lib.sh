# shellcheck shell=bash
# Shared helpers for the host scripts. Source it; do not run it.
# BSD stat (macOS) and GNU stat (Linux) take different flags; pick once here.

# STAT_LIST is used by list-files.sh, which sources this file.
# shellcheck disable=SC2034
if stat -f '%z' / >/dev/null 2>&1; then
  STAT_SIZE=(stat -f '%z')
  STAT_ID=(stat -L -f '%d:%i')
  STAT_LIST=(stat -f '%z|%m|%N')
else
  STAT_SIZE=(stat -c '%s')
  STAT_ID=(stat -L -c '%d:%i')
  STAT_LIST=(stat -c '%s|%Y|%n')
fi
# Content hash: SHA-256 by default, SHA-512 with HASH_ALGO=512. HASH_LEN is the hex length.
# HASH_OK is false for any other value; scripts that hash must stop on it (require_hash_algo).
HASH_ALGO="${HASH_ALGO:-256}"
case "$HASH_ALGO" in
  256|512) HASH_OK=true; HASH_LEN=$((HASH_ALGO / 4)) ;;
  *) HASH_OK=false; HASH_LEN=0 ;;
esac
if command -v "sha${HASH_ALGO}sum" >/dev/null; then HASHER=("sha${HASH_ALGO}sum"); else HASHER=(shasum -a "$HASH_ALGO"); fi

# Size in bytes, or MISSING.
file_size() { "${STAT_SIZE[@]}" "$1" 2>/dev/null || echo MISSING; }

# Content hash (see HASH_ALGO), or nothing when the file cannot be read.
file_hash() { "${HASHER[@]}" "$1" 2>/dev/null | cut -d' ' -f1; }

# True when the text is a full-length hash of the chosen algorithm.
is_hash() { [ ${#1} -eq "$HASH_LEN" ]; }

# Returns non-zero, with a message, when HASH_ALGO is not 256 or 512.
require_hash_algo() {
  $HASH_OK && return 0
  echo "HASH_ALGO must be 256 or 512, got: $HASH_ALGO" >&2
  return 1
}

# True when the two paths are one file (same path spelled twice, symlink, hard link).
same_file() { [ -L "$1" ] || [ -L "$2" ] || [ "$("${STAT_ID[@]}" "$1" 2>/dev/null)" = "$("${STAT_ID[@]}" "$2" 2>/dev/null)" ]; }
