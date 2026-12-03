#!/usr/bin/env python3
"""Summaries for sync-diagnose.sh, read from saved adb dumps.

Usage:
  python3 scripts/common/sync_report.py constraints dumpsys-jobscheduler.txt
  python3 scripts/common/sync_report.py last-sync dumpsys-content.txt
  python3 scripts/common/sync_report.py raw-contacts raw-contacts.txt
"""
import collections
import re
import sys

CAN_RUN = "(none: job can run)"
GOOGLE_ACCOUNT = re.compile(r"^Account (\S+) u\d+ com\.google$")
SYNC_TIME = re.compile(r"\d{4}-\d\d-\d\d \d\d:\d\d:\d\d")
RAW_CONTACT = re.compile(r"account_name=(.*), account_type=(.*), dirty=(\d), sourceid=(.*)$")


def read_text(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()


def unsatisfied_constraints(job_block):
    m = re.search(r"Unsatisfied constraints: ([A-Z_ ]+)", job_block)
    return m.group(1).split() if m else [CAN_RUN]


def count_sync_job_constraints(jobscheduler_dump):
    """How many SyncManager jobs wait on each unsatisfied JobScheduler constraint."""
    counts = collections.Counter()
    for block in re.split(r"\n  JOB #", jobscheduler_dump):
        if "SyncManagerJob=true" in block:
            counts.update(unsatisfied_constraints(block))
    return counts


def print_constraints(path):
    counts = count_sync_job_constraints(read_text(path))
    for constraint, n in counts.most_common():
        print(f"  {n:5d}  {constraint}")
    if counts.get("STORAGE_NOT_LOW"):
        print("  -> Sync jobs wait for free storage. Free space above the low threshold shown above.")


def last_contacts_syncs(content_dump):
    """(account, result, time) for the contacts authority of every Google account."""
    lines, account, found = content_dump.splitlines(), None, []
    for i, line in enumerate(lines):
        m = GOOGLE_ACCOUNT.match(line)
        if m:
            account = m.group(1)
        elif account and line.startswith("com.android.contacts "):
            when = SYNC_TIME.search(lines[i + 1] if i + 1 < len(lines) else "")
            found.append((account, " ".join(line.split()[-2:]), when.group(0) if when else "unknown"))
            account = None
    return found


def print_last_sync(path):
    for account, result, when in last_contacts_syncs(read_text(path)):
        print(f"  {account}: last {result} at {when}")


def count_raw_contacts(query_output):
    """account -> [total, waiting for upload, never uploaded] for Google raw contacts."""
    rows = collections.defaultdict(lambda: [0, 0, 0])
    for line in query_output.splitlines():
        m = RAW_CONTACT.search(line.strip())
        if not m or m.group(2) != "com.google":
            continue
        row = rows[m.group(1)]
        row[0] += 1
        row[1] += m.group(3) == "1"
        row[2] += m.group(4) in ("NULL", "")
    return rows


def print_raw_contacts(path):
    rows = count_raw_contacts(read_text(path))
    for account, (total, dirty, never) in sorted(rows.items()):
        print(f"  {account}: {total} / {dirty} / {never}")
    if not rows:
        print("  (no Google contacts found, or the query failed; see raw-contacts.txt)")


COMMANDS = {"constraints": print_constraints, "last-sync": print_last_sync, "raw-contacts": print_raw_contacts}


def main():
    if len(sys.argv) != 3 or sys.argv[1] not in COMMANDS:
        sys.exit(__doc__)
    COMMANDS[sys.argv[1]](sys.argv[2])


if __name__ == "__main__":
    main()
