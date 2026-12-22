import os
import tempfile
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class WebsiteNotesTests(unittest.TestCase):
    def test_no_notes_to_publish(self):
        home = Path(tempfile.mkdtemp())
        self.addCleanup(subprocess.run, ["trash", str(home)], check=True)
        # Only date is needed before argument validation. Never expose real Git.
        (home / "date").symlink_to(shutil.which("date"))
        for args, code, message in [
            ([], 2, "Usage:"),
            (["--all"], 1, "No published notes found."),
        ]:
            with self.subTest(args=args):
                result = subprocess.run(
                    [shutil.which("bash"), ROOT / "scripts/website-notes-update", *args],
                    env=dict(HOME=str(home), PATH=str(home), TYPST_ROOT=str(home / "work")),
                    cwd=home, capture_output=True, text=True, timeout=10,
                )
                self.assertEqual(result.returncode, code, result.stderr)
                self.assertTrue(result.stderr.startswith(message), result.stderr)
                self.assertEqual(os.listdir(home), ["date"])


if __name__ == "__main__":
    unittest.main()
