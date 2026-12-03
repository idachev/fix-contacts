#!/usr/bin/env python3
"""Builds the list of device files that are safe to delete: content-equal to the backup.

Inputs: the pairs list ("size|device|backup") and the two hash lists ("OK|sha256|device"),
one from the device and one from the backup. A device path goes into the output only when:
- it is under --allowed-prefix, has no "/../" or "/./", and is in the pairs list exactly once;
- both hash lists have exactly one OK line for it, each a 64-character hex SHA-256;
- the two hashes are equal.
Everything else stays on the device and is printed. Output lines are "sha256|device path",
the input of scripts/android/delete-verified.sh.

Usage:
  python3 scripts/common/make-delete-list.py pairs.tsv device-hashes.txt backup-hashes.txt \
      delete-list.txt --allowed-prefix /sdcard/DCIM/Camera/
"""
import argparse
import collections
import re
import sys
from typing import NamedTuple, Optional

HEX = re.compile(r"^[0-9a-f]{64}$")


class Candidate(NamedTuple):
    path: str
    count: int
    device_hash: Optional[str]
    backup_hash: Optional[str]


class Hashes(NamedTuple):
    device: dict
    backup: dict


def split_lines(path, maxsplit):
    with open(path, encoding="utf-8") as f:
        for line in f:
            yield line.rstrip("\n").split("|", maxsplit)


def read_pairs(path):
    """How often each device path is listed, and its size."""
    counts, sizes = collections.Counter(), {}
    for parts in split_lines(path, 2):
        if len(parts) == 3 and parts[0].isdigit():
            counts[parts[1]] += 1
            sizes[parts[1]] = int(parts[0])
    return counts, sizes


def read_ok_hashes(path):
    found = collections.defaultdict(list)
    for parts in split_lines(path, 2):
        if len(parts) == 3 and parts[0] == "OK":
            found[parts[2]].append(parts[1])
    return found


def is_allowed(path, allowed_prefix):
    return path.startswith(allowed_prefix) and "/../" not in path and "/./" not in path


def single_hash(hashes):
    return hashes[0] if len(hashes) == 1 and HEX.match(hashes[0]) else None


def keep_reason(candidate, allowed_prefix):
    """Why the file must stay on the device, or None when it is safe to delete."""
    if candidate.count != 1 or not is_allowed(candidate.path, allowed_prefix):
        return "outside the allowed folder or listed twice"
    if candidate.device_hash is None or candidate.backup_hash is None:
        return "hash missing, failed or repeated"
    if candidate.device_hash != candidate.backup_hash:
        return "different content"
    return None


def select_deletable(counts, allowed_prefix, hashes):
    rows, kept = [], collections.Counter()
    for path, count in sorted(counts.items()):
        candidate = Candidate(path, count, single_hash(hashes.device.get(path, [])), single_hash(hashes.backup.get(path, [])))
        reason = keep_reason(candidate, allowed_prefix)
        if reason is None:
            rows.append((candidate.backup_hash, path))
            continue
        kept[reason] += 1
        if reason == "different content":
            print(f"DIFFERENT: {path}", file=sys.stderr)
    return rows, kept


def parse_args():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("pairs", "device_hashes", "backup_hashes", "out"):
        p.add_argument(name)
    p.add_argument("--allowed-prefix", required=True, help="device folder the deletion may touch")
    a = p.parse_args()
    if not a.allowed_prefix.startswith("/") or not a.allowed_prefix.endswith("/"):
        sys.exit("--allowed-prefix must be an absolute folder ending with /")
    return a


def main():
    a = parse_args()
    counts, sizes = read_pairs(a.pairs)
    hashes = Hashes(read_ok_hashes(a.device_hashes), read_ok_hashes(a.backup_hashes))
    rows, kept = select_deletable(counts, a.allowed_prefix, hashes)
    with open(a.out, "w", encoding="utf-8") as f:
        f.write("".join(f"{digest}|{path}\n" for digest, path in rows))
    total = sum(sizes[path] for _, path in rows)
    print(f"pairs: {len(counts)}; safe to delete: {len(rows)} files, {total / 1024**3:.2f} GB, "
          f"under {a.allowed_prefix}; kept: {dict(kept)} -> {a.out}")


if __name__ == "__main__":
    main()
