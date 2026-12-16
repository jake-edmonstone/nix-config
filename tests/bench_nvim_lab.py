"""Compare nvim-lab, installed LazyVim and clean Neovim in disposable PTYs."""
import argparse
import fcntl
import struct
import json
import math
import os
import platform
import pty
import random
import re
import select
import shutil
import signal
import statistics
import subprocess
import tempfile
import termios
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
SUITES = ("startup", "editing", "navigation", "language", "custom")
FILES = ("", ".", "main.lua", "flake.nix", "main.typ", "main.py", "main.cpp",
         "main.md", "main.html", "main.ts", "Main.lean", "large.lua", "multi")
SIZE = (38, 132)
LEAN = next(Path.home().glob(".elan/toolchains/*/bin/lean"), None)


def fixture(path):
    path.mkdir()
    def git(*args):
        subprocess.run(["git", "-c", "core.hooksPath=/dev/null", *args], cwd=path,
                       check=True, capture_output=True)
    git("init", "-q")
    (path / "tree").mkdir()
    for i in range(400):
        (path / "tree" / f"item{i:03}.txt").write_text(f"sample {i}\n")
    (path / ".gitignore").write_text("*.ignore\n")
    (path / ".luarc.json").write_text('{"workspace.checkThirdParty":false}')
    (path / "main.lua").write_text("-- original\n")
    git("add", ".")
    git("-c", "user.name=Benchmark", "-c", "user.email=bench@example.invalid",
        "commit", "--no-gpg-sign", "-qm", "fixture")
    for i in range(20):
        (path / "tree" / f"item{i:03}.txt").write_text("modified\n")
        (path / "tree" / f"link{i}").symlink_to("../main.lua")
        (path / "tree" / f"{i}.ignore").touch()
    (path / "tree/item390.txt").rename(path / "new.txt")
    lines = "local function example() return math.sqrt(4) end\n" + "".join(
        f"function sample{i}() return {i} end\n" for i in range(499))
    for name, body in {
        "main.lua": lines, "large.lua": lines * 20,
        "flake.nix": "{ outputs = { self }: {}; }\n",
        "main.typ": "= Title\nSome text with $x^2$.\n" * 40,
        "main.md": "# Title\n\n- **example**\n" * 40,
        "main.html": "<html><body>Hello</body></html>\n",
        "main.ts": "const value: number = 3;\n", "main.py": "print(42)\n",
        "main.cpp": "int main() { return 0; }\n", "Main.lean": "#check Nat\n",
    }.items():
        (path / name).write_text(body)


def prepare(root, mode, source):
    base = root / mode
    base.mkdir()
    fixture(base / "project")
    if mode == "clean":
        return
    name = "nvim" if mode == "prod" else "nvim-lab"
    cfg = base / "config" / name
    shutil.copytree(source if mode != "prod" else ROOT / "config/nvim", cfg)
    if mode == "prod":
        data = Path(os.getenv("XDG_DATA_HOME", Path.home() / ".local/share")) / "nvim"
        for pkg in ("lazy.nvim", "LazyVim"):
            if not (data / "lazy" / pkg).is_dir():
                raise SystemExit(f"Missing installed {pkg}; refusing to bootstrap")
        for sub in ("lazy", "site"):
            shutil.copytree(data / sub, base / "data/nvim" / sub, symlinks=True)
        lazy = cfg / "lua/config/lazy.lua"
        lazy.write_text(lazy.read_text().replace("install = { colorscheme", "install = { missing = false, colorscheme"))


def trial(base, suite, file, n, cold):
    mode = base.name
    env = os.environ.copy()
    for key in ("OSC7577_TOKEN", "NVIM", "NVIM_APPNAME", "NVIM_LISTEN_ADDRESS", "REX_BLOCK", "TERM_PROGRAM"):
        env.pop(key, None)
    for key in ("config", "data", "state", "cache"):
        env[f"XDG_{key.upper()}_HOME"] = str(base / key)
    if cold:
        env["XDG_CACHE_HOME"] = tempfile.mkdtemp(dir=base)
    out = base / f"result-{time.time_ns()}.json"
    if file == "Main.lean":
        env["PATH"] = str(LEAN.parent) + os.pathsep + env["PATH"]
    env.update(BENCH_MODE=mode, BENCH_SUITE=suite,
               BENCH_N=str(n), BENCH_OUT=str(out), BENCH_DIR=str(HERE),
               NVIM_LOG_FILE=str(base / "nvim.log"), TERM="xterm-256color",
               GIT_TERMINAL_PROMPT="0", GIT_ALLOW_PROTOCOL="file")
    cmd = ["nvim-lab"] if mode == "lab" else ["nvim"]
    if mode == "clean":
        cmd.append("--clean")
    cmd += ["-n", "-i", "NONE", "--cmd", "lua dofile(vim.env.BENCH_DIR .. '/bench_driver.lua')"]
    cmd += ["main.lua", "main.typ", "main.md"] if file == "multi" else ([file] if file else [])
    master, slave = pty.openpty()
    fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", *SIZE, 0, 0))
    start = time.perf_counter()
    proc = subprocess.Popen(cmd, stdin=slave, stdout=slave, stderr=slave,
                            env=env, cwd=base / "project", start_new_session=True)
    os.close(slave)
    ready = None
    tail = b""
    try:
        while True:
            if ready is not None and proc.poll() is not None:
                break
            if time.perf_counter() - start > (10 if suite == "startup" else 45):
                raise TimeoutError(tail[-400:])
            if select.select([master], [], [], 0.1)[0]:
                try:
                    chunk = os.read(master, 65536)
                except OSError:
                    break
                if not chunk:
                    break
                replies = {b"\x1b[c": b"\x1b[?1;2c", b"\x1b[0c": b"\x1b[?1;2c",
                           b"\x1b]11;?": b"\x1b]11;rgb:2828/2a2a/3636\x07",
                           b"\x1b[5n": b"\x1b[0n", b"\x1b[6n": b"\x1b[1;1R"}
                requests = tail[-20:] + chunk
                answer = b"".join(replies[m.group()] for m in re.finditer(
                    b"|".join(map(re.escape, replies)), requests) if m.end() > len(requests) - len(chunk))
                if answer:
                    os.write(master, answer)
                if b"Press ENTER" in chunk or b"Press any key to continue" in chunk:
                    os.write(master, b"\r")
                tail = (tail + chunk)[-131072:]
                if ready is None and b"bench-ready" in tail:
                    ready = (time.perf_counter() - start) * 1000
            elif proc.poll() is not None:
                break
        if proc.wait(timeout=3) or ready is None:
            raise RuntimeError(tail[-400:])
    finally:
        if proc.poll() is None:
            os.killpg(proc.pid, signal.SIGKILL)
            proc.wait(timeout=5)
        os.close(master)
    result = json.loads(out.read_text())
    result["metrics"] = result["metrics"] or {}
    if result.get("error") or re.search(r"E\d+:|Lua callback:|stack traceback:", result["messages"]):
        raise RuntimeError(result)
    if suite == "startup":
        result["metrics"] = {("cold." if cold else "startup.") + ("directory" if file == "." else file or "empty"): [ready]}
    return result


def report(data, previous):
    groups = {}
    for label, doc in (("before", previous), ("", data)):
        for row in doc.get("runs", []):
            mode = row["mode"]
            if label and mode != "lab":
                continue
            for key, values in row["metrics"].items():
                groups.setdefault(key, {}).setdefault(label or mode, []).extend(values)
    modes = (["before"] if previous else []) + list(data["modes"])
    print("median / p95 (ms unless labeled)".ljust(40), *(m.rjust(17) for m in modes))
    for key, g in sorted(groups.items()):
        cells = []
        for mode in modes:
            v = sorted(g.get(mode, []))
            cells.append(f"{statistics.median(v):.3f}/{v[math.ceil(.95*len(v))-1]:.3f}" if v else "-")
        print(key.ljust(40), *(s.rjust(17) for s in cells))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--suite", choices=SUITES)
    p.add_argument("--quick", action="store_true")
    p.add_argument("--runs", type=int)
    p.add_argument("--compare", type=Path)
    p.add_argument("--output", type=Path)
    p.add_argument("--modes", nargs="+", choices=["clean", "prod", "lab"],
                   default=["clean", "prod", "lab"])
    args = p.parse_args()
    previous = json.loads(args.compare.read_text()) if args.compare else {}
    root = Path(tempfile.mkdtemp(prefix="nvim-bench-", dir="/tmp"))
    output = args.output or root / "results.json"
    print("Workspace:", root, "Report:", output, flush=True)
    for mode in args.modes:
        prepare(root, mode, ROOT / "config/nvim-lab")
    data = dict(modes=args.modes, platform=platform.platform(), size=SIZE, quick=args.quick,
                revision=subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
                runs=[], errors=[])
    rng = random.Random(13)
    for suite in ([args.suite] if args.suite else SUITES):
        files = (FILES[:5] if args.quick else FILES) if suite == "startup" else ("main.lua",)
        for file in files:
            if file == "Main.lean" and not LEAN:
                print("Skipping Lean: no local toolchain")
                continue
            print(suite, file, flush=True)
            rounds = (args.runs or (4 if args.quick else 16)) if suite == "startup" else (1 if args.quick else 3)
            for i in range(rounds):
                for mode in rng.sample(args.modes, len(args.modes)):
                    try:
                        row = trial(root / mode, suite, file, 5 if args.quick else 30, suite == "startup" and i == 0)
                        data["runs"].append(dict(mode=mode, suite=suite, **row))
                        if row["skipped"]:
                            print(mode, row["skipped"], flush=True)
                    except Exception as e:
                        error = f"{mode} {suite} {file}: {str(e)[-600:]}"
                        print(error, flush=True)
                        data["errors"].append(error)
                        continue
            output.write_text(json.dumps(data, indent=2))
    report(data, previous)
    if data["errors"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
