#!/usr/bin/env python3
"""Pairs device files with backup files that have the same file name and the same size.

Both inputs are "size|mtime|path" lists from list-files.sh (android/ and host/). A device
file is paired only when exactly one backup file has its name and size; the backup copy may
sit in another folder (for example a year subfolder). The output is "size|device|backup".
This is only the first filter: confirm content with SHA-256 before deleting anything.

Usage:
  python3 scripts/common/match-by-name-size.py device.tsv backup.tsv pairs.tsv \
      [--name-regex '^(IMG|VID)2023'] [--device-prefix /sdcard/DCIM/Camera/] [--no-subfolders]
"""
import argparse
import collections
import os
import re
import sys


def read_list(path):
    """(size, path) for every "size|mtime|path" line."""
    with open(path, encoding="utf-8") as f:
        parts = (line.rstrip("\n").split("|", 2) for line in f)
        return [(int(p[0]), p[2]) for p in parts if len(p) == 3 and p[0].isdigit()]


def index_by_name_and_size(rows):
    index = collections.defaultdict(list)
    for size, path in rows:
        index[(os.path.basename(path), size)].append(path)
    return index


def pair_one(entry, backup, args):
    """(status, backup path or None) for one (size, path) device file."""
    size, path = entry
    if args.no_subfolders and "/" in path[len(args.device_prefix):]:
        return "skipped: in a subfolder", None
    hits = backup.get((os.path.basename(path), size), [])
    if len(hits) == 1:
        return "paired", hits[0]
    return ("no backup copy" if not hits else "several backup copies"), None


def pair_all(device_rows, backup, args):
    name_re = re.compile(args.name_regex)
    stats, pairs = collections.Counter(), []
    for size, path in device_rows:
        if not path.startswith(args.device_prefix) or not name_re.search(os.path.basename(path)):
            continue
        status, copy = pair_one((size, path), backup, args)
        stats[status] += 1
        if copy:
            pairs.append((size, path, copy))
        elif status != "skipped: in a subfolder":
            print(f"not paired ({status}): {path}", file=sys.stderr)
    return pairs, stats


def parse_args():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("device", "backup", "out"):
        p.add_argument(name)
    p.add_argument("--name-regex", default="", help="only device files whose name matches")
    p.add_argument("--device-prefix", default="", help="only device files under this folder")
    p.add_argument("--no-subfolders", action="store_true", help="skip device files in subfolders of --device-prefix")
    return p.parse_args()


def main():
    args = parse_args()
    backup = index_by_name_and_size(read_list(args.backup))
    pairs, stats = pair_all(read_list(args.device), backup, args)
    with open(args.out, "w", encoding="utf-8") as f:
        f.write("".join(f"{size}|{path}|{copy}\n" for size, path, copy in pairs))
    total = sum(size for size, _, _ in pairs)
    print(f"{dict(stats)}; paired {total / 1024**3:.2f} GB -> {args.out}")


if __name__ == "__main__":
    main()
