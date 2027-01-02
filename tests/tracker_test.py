import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "config/tracker"))
import storage


class Tracker(unittest.TestCase):
    def setUp(self):
        home = tempfile.mkdtemp(prefix="tracker-test-")
        self.addCleanup(subprocess.run, ["trash", home], check=True)
        self.enterContext(patch.dict(os.environ, XDG_DATA_HOME=home))

    def connect(self):
        db = storage.connect()
        self.addCleanup(db.close)
        return db

    def test_cli(self):
        def run(*args):
            return json.loads(subprocess.check_output(["tracker", *args]))

        self.assertIsNone(run("current"))
        name = "Research: café, 'x'"
        a = run("start", name)
        self.assertEqual(a, run("start", name))
        b = run("start", "today")
        self.assertFalse(run("stop", str(a["id"])))
        self.assertEqual(b, run("current"))
        self.assertEqual(run("export")[0]["stopped"], b["started"])
        self.assertTrue(run("stop", str(b["id"])))
        self.assertIsNone(run("current"))

    def test_add_cli(self):
        def add(start, end):
            return json.loads(subprocess.check_output(
                ["tracker", "add", "Late study", start, end], env=dict(os.environ, TZ="UTC")
            ))

        later = add("2020-01-02 09:00", "10:30")
        earlier = add("2020-01-01 23:00", "2020-01-02 01:00")
        self.assertEqual(later["stopped"] - later["started"], 5400)
        self.assertEqual(earlier["stopped"] - earlier["started"], 7200)
        self.assertEqual(storage.export(self.connect()), [earlier, later])

    def test_backfill(self):
        db = self.connect()
        with patch("storage.time.time", return_value=100):
            active = storage.start(db, "Now")
        with patch("storage.time.time", return_value=200):
            storage.add(db, "Before", 80, 100)
            storage.add(db, "Earlier", 60, 80)
            for start, end in [(50, 61), (65, 70), (50, 90), (101, 120), (50, 50), (50, 40), (201, 220)]:
                with self.assertRaises(ValueError):
                    storage.add(db, "Invalid", start, end)
        self.assertEqual(storage.current(db), active)
        self.assertEqual(len(storage.export(db)), 3)
        with patch("storage.time.time", return_value=90):
            with self.assertRaisesRegex(ValueError, "Clock"):
                storage.stop(db)

    def test_export_after_change(self):
        def run(*args):
            return json.loads(subprocess.check_output(["tracker", "--export", *args]))

        db = self.connect()
        self.assertEqual(run("stop"), [])
        first = run("start", "--export")
        self.assertEqual(first, run("start", "--export"))
        second = run("start", "B")
        self.assertEqual(second, storage.export(db))
        self.assertEqual(second, run("stop", str(first[0]["id"])))
        stopped = run("stop", str(second[-1]["id"]))
        self.assertIsNotNone(stopped[-1]["stopped"])
        self.assertEqual(stopped, storage.export(db))

    def test_invalid_id(self):
        for value in ("0", "-1", "abc", str(2**63)):
            result = subprocess.run(["tracker", "stop", value], capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("interval ID", result.stderr)
            self.assertNotIn("Traceback", result.stderr)

    def test_race_on_first_launch(self):
        jobs = [subprocess.Popen(["tracker", "start", str(i)], stdout=subprocess.PIPE) for i in range(8)]
        for job in jobs:
            job.communicate(timeout=5)
            self.assertEqual(job.returncode, 0)
        rows = storage.export(self.connect())
        self.assertEqual(len(rows), 8)
        self.assertEqual(sum(r["stopped"] is None for r in rows), 1)
        for a, b in zip(rows, rows[1:]):
            self.assertEqual(a["stopped"], b["started"])

    def test_one_active_timer(self):
        db = self.connect()
        active = storage.start(db, "today")
        with self.assertRaises(sqlite3.IntegrityError):
            db.execute("INSERT INTO intervals(task, started) VALUES ('other', 1)")
        self.assertEqual(storage.current(db), active)

    def test_clock_rollback(self):
        db = self.connect()
        with patch("storage.time.time", side_effect=[100, 99, 99, 110, 105]):
            active = storage.start(db, "A")
            with self.assertRaisesRegex(ValueError, "Clock"):
                storage.stop(db)
            with self.assertRaisesRegex(ValueError, "Clock"):
                storage.start(db, "B")
            self.assertEqual(storage.current(db), active)
            self.assertTrue(storage.stop(db))
            with self.assertRaisesRegex(ValueError, "Clock"):
                storage.start(db, "B")
            self.assertIsNone(storage.current(db))

    def test_failed_switch(self):
        db = self.connect()
        active = storage.start(db, "original")
        db.execute("CREATE TRIGGER fail BEFORE INSERT ON intervals BEGIN SELECT RAISE(ABORT,'failed'); END")
        with self.assertRaises(sqlite3.IntegrityError):
            storage.start(db, "other")
        self.assertFalse(db.in_transaction)
        self.assertEqual(storage.current(self.connect()), active)


if __name__ == "__main__":
    unittest.main()
