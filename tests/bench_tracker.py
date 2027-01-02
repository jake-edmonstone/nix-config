"""Benchmark the packaged tracker in a private, disposable data directory."""
import argparse
from contextlib import ExitStack, closing
import json
import math
import os
from pathlib import Path
import statistics
import subprocess
import sys
import tempfile
import time
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "config/tracker"))
import storage


def main():
    parser = argparse.ArgumentParser(description="First call and median/p95 in milliseconds")
    parser.add_argument("--tracker", default="tracker")
    parser.add_argument("--count", type=int, default=100)
    parser.add_argument("--size", type=int, default=131)
    args = parser.parse_args()
    if args.count < 20 or args.size < 0:
        parser.error("Require count >= 20 and size >= 0")
    with ExitStack() as stack:
        home = tempfile.mkdtemp(prefix="tracker-bench-")
        stack.callback(subprocess.run, ["trash", home], check=True)
        stack.enter_context(patch.dict(os.environ, XDG_DATA_HOME=home, HOME=home))
        db = stack.enter_context(closing(storage.connect()))
        benchmark(args, db, home)


def benchmark(args, db, home):
    # A GUI wrapper may pin its data path. Prove isolation before issuing writes.
    with db:
        db.execute("INSERT INTO intervals(task, started) VALUES (?, 0)", (home,))
    if json.loads(subprocess.check_output([args.tracker, "current"])) != storage.current(db):
        sys.exit("Tracker did not use the benchmark database")
    with db:
        db.execute("DELETE FROM intervals WHERE task = ?", (home,))
    with db:
        db.executemany("INSERT INTO intervals(task, started, stopped) VALUES (?,?,?)", (
            (f"task{i % 18}", 1609459200 + i * 60, 1609459230 + i * 60)
            for i in range(args.size)
        ))

    def run(*command):
        before = time.perf_counter_ns()
        data = json.loads(subprocess.check_output([args.tracker, *command]))
        return data, (time.perf_counter_ns() - before) / 1e6

    rows, elapsed = run("export")
    assert len(rows) == args.size
    print(f"First export {elapsed:.2f} ms ({args.size} rows)", flush=True)
    def reset():
        with db:
            db.execute("DELETE FROM intervals WHERE id > ?", (args.size,))

    samples = {}
    for i in range(args.count + 3):
        rows, export = run("export")
        assert len(rows) == args.size
        a, start = run("start", "A")
        active, current = run("current")
        b, switch = run("start", "B")
        rows, refresh = run("export")
        ok, stop = run("stop", str(b["id"]))
        assert a == active and len(rows) == args.size + 2 and rows[-1] == b and ok
        reset()
        first, combined_start = run("--export", "start", "A")
        second, combined_switch = run("--export", "start", "B")
        last, combined_stop = run("--export", "stop", str(second[-1]["id"]))
        assert len(first) == args.size + 1 and first[-1]["task"] == "A"
        assert len(second) == args.size + 2 and second[-1]["task"] == "B"
        assert last[-1]["stopped"] is not None
        reset()
        if i >= 3:
            for key, ms in {
                "start": start, "current": current, "switch": switch, "stop": stop,
                "export": export, "switch+export": switch + refresh,
                "--export start": combined_start, "--export switch": combined_switch,
                "--export stop": combined_stop,
            }.items():
                samples.setdefault(key, []).append(ms)
    for key, values in samples.items():
        tail = sorted(values)[math.ceil(0.95 * len(values)) - 1]
        print(f"{key}: median {statistics.median(values):.2f}, p95 {tail:.2f} ms")


if __name__ == "__main__":
    main()
