"""Compare the fast Git item with installed Tide in disposable repositories."""
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FISH = (ROOT / "modules/fish.nix").read_text()
ITEM = FISH.split("_tide_item_fastgit = ''", 1)[1].split("'';", 1)[0]


@unittest.skipUnless(shutil.which("fish") and shutil.which("trash"), "need Fish and trash")
class TideGit(unittest.TestCase):
    def setUp(self):
        if subprocess.run(["fish", "-c", "type -q _tide_item_git"]).returncode:
            self.skipTest("Tide is not installed")
        self.root = Path(tempfile.mkdtemp(prefix="tide git "))
        self.addCleanup(subprocess.run, ["trash", str(self.root)], check=True)
        self.repo = self.root / "repo"
        self.repo.mkdir()
        self.git("init", "-b", "main")

    def git(self, *args, conflict=False):
        result = subprocess.run(
            ["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
             "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgsign=false", *args],
            cwd=self.repo, capture_output=True)
        self.assertEqual(result.returncode, int(conflict), result.stderr)

    def compare(self, path=None, fast=True):
        script = """
function _tide_item_fastgit
%s
end
_tide_parent_dirs
# Tide passes the escaped paths through a second fish -c.
set -g _tide_parent_dirs (string unescape -- $_tide_parent_dirs)
set -g _tide_side left
set -g add_prefix
set -gx _tide_location_color (set_color $tide_git_color_branch)
""" % ITEM
        def render(item):
            p = subprocess.run(["fish", "-c", script + item], cwd=path or self.repo,
                               capture_output=True, text=True, timeout=5)
            self.assertEqual(p.stderr, "")
            return re.sub(r"\x1b\[[0-9;]*m", "", p.stdout)
        expected = render("_tide_item_git")
        trace = self.root / "trace"
        trace.write_text("")
        script += f'set -gx GIT_TRACE "{trace}"\n'
        actual = render("_tide_item_fastgit")
        self.assertEqual(actual, expected)
        if fast:
            self.assertTrue(actual.strip())
            calls = trace.read_text().splitlines()
            self.assertEqual(sum("built-in: git" in line for line in calls), 1)
            self.assertIn("--porcelain=v2", trace.read_text())

    def test_prompt(self):
        self.compare(self.root, fast=False)
        self.compare()
        file = self.repo / "example"
        file.write_text("initial\n")
        self.git("add", ".")
        self.git("commit", "-m", "initial")
        self.git("branch", "other")
        self.git("branch", "--set-upstream-to=other")
        self.compare()
        subdir = self.repo / "nested folder"
        subdir.mkdir()
        self.compare(subdir)
        file.write_text("main\n")
        self.git("commit", "-am", "main")
        self.git("mv", "example", "new name")
        (self.repo / "new name").write_text("changed\n")
        (self.repo / "untracked").touch()
        self.compare()
        self.git("stash", "push", "-u")
        self.compare()
        self.git("worktree", "add", str(self.root / "linked"), "-b", "linked")
        self.compare(self.root / "linked", fast=False)
        self.git("switch", "--detach")
        self.compare(fast=False)
        self.git("switch", "other")
        file.write_text("other\n")
        self.git("commit", "-am", "other")
        self.git("switch", "main")
        self.compare()
        self.git("merge", "other", conflict=True)
        self.compare(fast=False)
        self.git("merge", "--abort")
        self.git("rebase", "other", conflict=True)
        self.compare(fast=False)
