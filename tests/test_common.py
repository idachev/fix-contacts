"""Tests for scripts/common. Standard library only: python3 -m unittest discover tests"""
import json
import os
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COMMON = os.path.join(ROOT, "scripts", "common")
sys.path.insert(0, COMMON)

import storage_report  # noqa: E402  (needs the path above)
import sync_report  # noqa: E402

H_A, H_B = "a" * 64, "b" * 64


def run(script, *args):
    return subprocess.run([sys.executable, os.path.join(COMMON, script), *args], capture_output=True, text=True)


class TempDir(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.dir = self._tmp.name

    def tearDown(self):
        self._tmp.cleanup()

    def write(self, name, text):
        path = os.path.join(self.dir, name)
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)
        return path

    def read(self, name):
        with open(os.path.join(self.dir, name), encoding="utf-8") as f:
            return f.read()


class SyncReport(unittest.TestCase):
    def test_counts_only_sync_manager_jobs_by_unsatisfied_constraint(self):
        dump = ("\n  JOB #1000/1: a SyncManagerJob=true\n    Unsatisfied constraints: STORAGE_NOT_LOW IDLE [0xc]\n"
                "\n  JOB #1000/2: b SyncManagerJob=true\n    Satisfied constraints: CONNECTIVITY\n"
                "\n  JOB #10/3: c other\n    Unsatisfied constraints: STORAGE_NOT_LOW\n")
        counts = sync_report.count_sync_job_constraints(dump)
        self.assertEqual(counts, {"STORAGE_NOT_LOW": 1, "IDLE": 1, sync_report.CAN_RUN: 1})

    def test_reads_last_contacts_sync_of_each_google_account(self):
        dump = ("Account one@example.com u0 com.google\n"
                "com.android.contacts  1  true  Total  3  0  0  0  0  0  3  0  0  1s  LOCAL SUCCESS\n"
                "                      Today   1s   2026-01-21 14:28:22\n"
                "Account other u0 com.whatsapp\n"
                "com.android.contacts  1  true  Total  0  0  0  0  0  0  0  0  0  0s  POLL SUCCESS\n")
        self.assertEqual(sync_report.last_contacts_syncs(dump),
                         [("one@example.com", "LOCAL SUCCESS", "2026-01-21 14:28:22")])

    def test_counts_raw_contacts_waiting_and_never_uploaded(self):
        rows = ("Row: 0 account_name=a@example.com, account_type=com.google, dirty=1, sourceid=NULL\n"
                "Row: 1 account_name=a@example.com, account_type=com.google, dirty=0, sourceid=123\n"
                "Row: 2 account_name=x, account_type=com.whatsapp, dirty=1, sourceid=NULL\n")
        self.assertEqual(dict(sync_report.count_raw_contacts(rows)), {"a@example.com": [2, 1, 1]})


class StorageReport(unittest.TestCase):
    def test_sorts_apps_by_app_plus_data(self):
        dump = ('Package Names: ["small","big"]\nApp Sizes: [1,10]\nApp Data Sizes: [1,10]\n'
                "Cache Sizes: [0,5]\nPhotos Size: 2048\n")
        self.assertEqual([a[0] for a in storage_report.apps_by_size(dump)], ["big", "small"])
        self.assertEqual(storage_report.category_sizes(dump), [("Photos Size", 2048)])


class MatchByNameAndSize(TempDir):
    def test_pairs_only_a_single_copy_with_the_same_name_and_size(self):
        dev = self.write("dev.tsv", "3|1|/d/Camera/IMG1.jpg\n3|1|/d/Camera/IMG2.jpg\n"
                                    "3|1|/d/Camera/IMG3.jpg\n3|1|/d/Camera/sub/IMG4.jpg\n")
        bak = self.write("bak.tsv", "3|1|/b/2023/IMG1.jpg\n4|1|/b/IMG2.jpg\n3|1|/b/x/IMG3.jpg\n"
                                    "3|1|/b/y/IMG3.jpg\n3|1|/b/IMG4.jpg\n")
        r = run("match-by-name-size.py", dev, bak, os.path.join(self.dir, "pairs.tsv"),
                "--device-prefix", "/d/Camera/", "--no-subfolders")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.read("pairs.tsv"), "3|/d/Camera/IMG1.jpg|/b/2023/IMG1.jpg\n")


class MakeDeleteList(TempDir):
    def make(self, lists, prefix="/d/"):
        """lists = (pairs, device hashes, backup hashes) as text."""
        args = [self.write(n, t) for n, t in zip(("p", "dh", "bh"), lists)]
        return run("make-delete-list.py", *args, os.path.join(self.dir, "out"), "--allowed-prefix", prefix)

    def test_lists_only_equal_hashes_inside_the_allowed_folder(self):
        pairs = "3|/d/same|/b/same\n3|/d/diff|/b/diff\n3|/d/../x|/b/x\n3|/e/out|/b/out\n3|/d/miss|/b/miss\n"
        device = f"OK|{H_A}|/d/same\nOK|{H_A}|/d/diff\nOK|{H_A}|/d/../x\nOK|{H_A}|/e/out\n"
        backup = f"OK|{H_A}|/d/same\nOK|{H_B}|/d/diff\nOK|{H_A}|/d/../x\nOK|{H_A}|/e/out\nOK|{H_A}|/d/miss\n"
        r = self.make((pairs, device, backup))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.read("out"), f"{H_A}|/d/same\n")

    def test_refuses_a_path_listed_twice_or_a_repeated_hash(self):
        r = self.make(("3|/d/a|/b/a\n3|/d/a|/b/a2\n3|/d/c|/b/c\n", f"OK|{H_A}|/d/a\nOK|{H_A}|/d/c\nOK|{H_A}|/d/c\n",
                       f"OK|{H_A}|/d/a\nOK|{H_A}|/d/c\n"))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.read("out"), "")

    def test_rejects_a_relative_allowed_folder(self):
        r = self.make(("", "", ""), prefix="d/")
        self.assertNotEqual(r.returncode, 0)


if __name__ == "__main__":
    unittest.main()
