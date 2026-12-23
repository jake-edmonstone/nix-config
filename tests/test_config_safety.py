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
        # Never expose real Git during argument validation.
        for args, code, message in [
            ([], 2, "Usage:"),
            (["--all"], 1, "No published notes found."),
        ]:
            with self.subTest(args=args):
                result = subprocess.run(
                    [shutil.which("nu"), "-n", ROOT / "scripts/website-notes-update", *args],
                    env=dict(HOME=str(home), PATH=str(home), TYPST_ROOT=str(home / "work")),
                    cwd=home, capture_output=True, text=True, timeout=10,
                )
                self.assertEqual(result.returncode, code, result.stderr)
                self.assertTrue(result.stderr.startswith(message), result.stderr)
                self.assertEqual(os.listdir(home), [])


class PublishingTests(unittest.TestCase):
    def setUp(self):
        self.home = Path(tempfile.mkdtemp(prefix="publishing test "))
        self.addCleanup(subprocess.run, ["trash", str(self.home)], check=True)
        self.work = self.home / "work"
        self.site = self.home / "projects/jake-edmonstone.github.io"
        self.env = dict(HOME=str(self.home), PATH=f"{self.home}:{os.environ['PATH']}",
                        TYPST_ROOT=str(self.work), TMPDIR=str(self.home),
                        GIT_ALLOW_PROTOCOL="file", GIT_CONFIG_NOSYSTEM="1")
        typst = self.home / "typst"
        typst.write_text(f"""#!{shutil.which('python3')}
from pathlib import Path
import sys
source, output = map(Path, sys.argv[-2:])
if source.name == "main.typ":
    assert "target=website" in sys.argv
if source.read_text() == "fail":
    sys.exit(1)
output.write_bytes(source.read_bytes())
""")
        typst.chmod(0o755)
        for repo in (self.work, self.site):
            repo.mkdir(parents=True)
            self.git(repo, "init", "-b", "main")
            self.git(repo, "config", "user.email", "test@example.com")
            self.git(repo, "config", "user.name", "Test")
            self.git(repo, "config", "push.autoSetupRemote", "true")
            remote = self.home / (repo.name + ".git")
            self.git(repo, "init", "--bare", "-b", "main", remote)
            self.git(repo, "remote", "add", "origin", remote)
            (repo / "unrelated").write_text("staged")
            self.git(repo, "add", "unrelated")
        self.notes = self.site / "documents/course-notes"
        self.notes.mkdir(parents=True)

    def git(self, repo, *args):
        return subprocess.check_output(["git", "-C", repo, *args], env=self.env, text=True).strip()

    def publish(self, name, *args, success=True):
        result = subprocess.run(["nu", "-n", ROOT / "scripts" / name, *args], cwd=self.home,
                                env=self.env, capture_output=True, text=True, timeout=20)
        self.assertEqual(result.returncode == 0, success, result.stderr)
        if success:
            for repo in (self.work, self.site):
                self.assertEqual(self.git(repo, "diff", "--cached", "--name-only"), "unrelated")
                self.assertEqual(self.git(repo, "rev-parse", "HEAD"),
                                 self.git(repo, "rev-parse", "origin/main"))

    def test_notes(self):
        for course in ("a", "b"):
            path = self.work / "academic/undergrad/term" / course / "notes"
            path.mkdir(parents=True)
            (path / "main.typ").write_text("a" if course == "a" else "fail")
            (self.notes / f"{course}-notes.pdf").write_text("old")
        self.publish("website-notes-update", "--all", success=False)
        self.assertEqual((self.notes / "a-notes.pdf").read_text(), "old")
        self.publish("website-notes-update", "a", "a")
        self.assertEqual((self.notes / "a-notes.pdf").read_text(), "a")
        self.publish("website-notes-update", "a")
        self.assertEqual(self.git(self.site, "rev-list", "--count", "HEAD"), "1")
        (self.work / "academic/undergrad/term/b/notes/main.typ").write_text("b")
        self.publish("website-notes-update", "--all")
        self.assertEqual((self.notes / "b-notes.pdf").read_text(), "b")

    def test_resume(self):
        folder = self.work / "professional"
        folder.mkdir()
        for name in ("resume", "cv", "shared"):
            (folder / f"{name}.typ").write_text(name)
        self.publish("resume-update")
        for name in ("resume", "cv"):
            self.assertEqual((self.site / f"documents/{name}.pdf").read_text(), name)


if __name__ == "__main__":
    unittest.main()
