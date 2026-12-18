"""Measure headless, simulated PTY and current-terminal startup or query costs."""
import argparse
import json
import os
from pathlib import Path
import random
import shutil
import subprocess
import tempfile
import time

import bench_nvim as bench


def local(base, binary, variant, file):
    env = os.environ.copy()
    for key in ("NVIM", "NVIM_APPNAME", "NVIM_LISTEN_ADDRESS", "BENCH_PROBE"):
        env.pop(key, None)
    if variant != "resume":
        env.pop("OSC7577_TOKEN", None)
    for key in ("config", "cache", "data", "state"):
        env[f"XDG_{key.upper()}_HOME"] = str(base / key)
    out = base / f"sample-{time.time_ns()}.json"
    env.update(BENCH_LOCAL="1", BENCH_PROFILE="1", BENCH_DIR=str(bench.HERE),
               BENCH_OUT=str(out), NVIM_LOG_FILE=str(base / "nvim.log"),
               BENCH_SUITE="queries" if variant == "queries" else "startup",
               GIT_TERMINAL_PROMPT="0", GIT_ALLOW_PROTOCOL="file")
    cmd = [binary, "-n", "-i", "NONE"]
    if variant.startswith("clean"):
        cmd.append("--clean")
    if variant.endswith("headless") or variant == "queries":
        cmd.append("--headless")
    cmd.extend(["--cmd", "lua dofile(vim.env.BENCH_DIR .. '/bench_driver.lua')"])
    if file:
        cmd.append(file)
    env["BENCH_START"] = str(time.time_ns() // 1000)
    subprocess.run(cmd, env=env, cwd=base / "project", check=True, timeout=30)
    row = json.loads(out.read_text())
    if row.get("error") or row["skipped"] or "stack traceback:" in row["messages"]:
        raise RuntimeError(row)
    if variant == "resume" and not row["resume"]:
        raise RuntimeError("Rex resume handler did not load")
    if variant != "queries":
        row["metrics"].update({k: [v] for k, v in row["phases"].items()})
    return row


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", default="nvim")
    parser.add_argument("--runs", type=int, default=5)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--queries", action="store_true")
    parser.add_argument("--terminal", action="store_true", help="use the current TTY as well")
    parser.add_argument("--resume", action="store_true", help="only in a disposable Rex pane")
    args = parser.parse_args()
    if args.runs < 1 or not shutil.which(args.binary):
        parser.error("provide a positive run count and an executable editor")
    if args.queries and args.terminal:
        parser.error("query measurements run headless only")
    if args.resume and not (args.terminal and os.getenv("OSC7577_TOKEN")):
        parser.error("--resume requires --terminal inside Rex")
    if args.terminal and not (os.isatty(0) and os.isatty(1)):
        parser.error("--terminal requires an interactive terminal")
    binary = str(Path(shutil.which(args.binary)).absolute())
    root = Path(tempfile.mkdtemp(prefix="nvim-terminal-", dir="/tmp"))
    print("Workspace:", root, flush=True)
    modes = ["clean-headless", "headless", "clean", "nvim"]
    if args.terminal:
        modes += ["clean-terminal", "terminal"]
    if args.resume:
        modes.append("resume")
    if args.queries:
        modes = ["queries"]
    for mode in modes:
        if mode in ("clean", "nvim"):
            bench.prepare(root, mode)
        else:
            (root / mode).mkdir()
            bench.fixture(root / mode / "project")
    data = dict(binary=os.path.realpath(binary), modes=modes, runs=[])
    rng = random.Random(41)
    for file in ([""] if args.queries else ["", "main.lua", "test.cpp"]):
        for i in range(args.runs + 1):
            for mode in rng.sample(modes, len(modes)):
                if mode in ("clean", "nvim"):
                    row = bench.trial(root / mode, "startup", file, 1, False, binary, True)
                    row["metrics"] = {"redraw": next(iter(row["metrics"].values())),
                                      **{k: [v] for k, v in row["phases"].items()}}
                else:
                    row = local(root / mode, binary, mode, file)
                if i:
                    if not args.queries:
                        row["metrics"] = {(file or "empty") + "." + k: v for k, v in row["metrics"].items()}
                    data["runs"].append(dict(mode=mode, **row))
        (args.output or root / "results.json").write_text(json.dumps(data, indent=2))
    bench.report(data, {})


if __name__ == "__main__":
    main()
