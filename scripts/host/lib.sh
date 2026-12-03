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
if command -v sha256sum >/dev/null; then SHA256=(sha256sum); else SHA256=(shasum -a 256); fi

# Size in bytes, or MISSING.
file_size() { "${STAT_SIZE[@]}" "$1" 2>/dev/null || echo MISSING; }

# SHA-256 of the content, or nothing when the file cannot be read.
file_sha256() { "${SHA256[@]}" "$1" 2>/dev/null | cut -d' ' -f1; }

# True when the two paths are one file (same path spelled twice, symlink, hard link).
same_file() { [ -L "$1" ] || [ -L "$2" ] || [ "$("${STAT_ID[@]}" "$1" 2>/dev/null)" = "$("${STAT_ID[@]}" "$2" 2>/dev/null)" ]; }
