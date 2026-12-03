#!/usr/bin/env python3
"""Storage categories and the biggest apps, from a saved `adb shell dumpsys diskstats`.

Usage: python3 scripts/common/storage_report.py diskstats.txt [top-apps]
"""
import json
import re
import sys

GB = 1024 ** 3
CATEGORIES = ("App Size", "App Data Size", "App Cache Size", "Photos Size", "Videos Size",
              "Audio Size", "Downloads Size", "Other Size")


def read_text(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()


def category_sizes(diskstats):
    """(category, bytes) for every category the dump has."""
    found = []
    for key in CATEGORIES:
        m = re.search(rf"^{key}: (\d+)$", diskstats, re.M)
        if m:
            found.append((key, int(m.group(1))))
    return found


def json_list(diskstats, name):
    m = re.search(rf"^{re.escape(name)}: (\[.*\])$", diskstats, re.M)
    return json.loads(m.group(1)) if m else []


def apps_by_size(diskstats):
    """(package, app bytes, data bytes, cache bytes), biggest app + data first."""
    columns = [json_list(diskstats, n) for n in ("Package Names", "App Sizes", "App Data Sizes", "Cache Sizes")]
    return sorted(zip(*columns), key=lambda r: -(r[1] + r[2]))


def main():
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    diskstats = read_text(sys.argv[1])
    top = int(sys.argv[2]) if len(sys.argv) == 3 else 15
    for key, size in category_sizes(diskstats):
        print(f"  {key:16} {size / GB:6.2f} GB")
    print()
    for name, app, data, cache in apps_by_size(diskstats)[:top]:
        print(f"  {(app + data) / GB:5.2f} GB  (cache {cache / GB:4.2f})  {name}")


if __name__ == "__main__":
    main()
