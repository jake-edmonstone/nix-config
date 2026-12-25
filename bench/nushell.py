"""Time the installed Nushell prompt in a PTY, without touching command history."""

import argparse
import math
import os
from pathlib import Path
import pty
import random
import re
import select
import shutil
import statistics
import subprocess
import termios
import time
from collections import defaultdict

HOME = Path.home()
CONFIG = HOME / ".config/nushell"
ANSI = re.compile(rb"\x1b(?:\][^\x07]*?(?:\x07|\x1b\\)|\[[0-?]*[ -/]*[@-~]|[78])", re.S)
PROMPT = "λ".encode()


def environment(binary, nested):
    env = dict(HOME=str(HOME), USER=os.environ["USER"], TERM="xterm-256color",
               TERM_PROGRAM="rex", LANG="en_US.UTF-8", PATH="/usr/bin:/bin:/usr/sbin:/sbin",
               SHELL=binary)
    if not nested:
        return env
    # Inherit the target's login exports, not the runner's shell or Rex tokens.
    raw = subprocess.check_output(
        [binary, "--config-home", CONFIG, "--no-history", "-l", "-c", "^/usr/bin/env -0"],
        env=env, timeout=10,
    )
    return dict(item.split("=", 1) for item in os.fsdecode(raw).split("\0") if item)


def measure(binary, env, nested, cwd, branch, typing=False):
    args = [binary, "--config-home", str(CONFIG), "--no-history", "-i" if nested else "-il"]
    start = time.monotonic()
    pid, fd = pty.fork()
    if pid == 0:
        try:
            termios.tcsetwinsize(0, (40, 140))
            os.chdir(cwd)
            os.execve(binary, args, dict(env, PWD=str(cwd)))
        finally:
            os._exit(1)

    data = b""

    def wait(marker):
        nonlocal data
        deadline = time.monotonic() + 4
        while marker not in ANSI.sub(b"", data):
            left = deadline - time.monotonic()
            if left <= 0 or not select.select([fd], [], [], left)[0]:
                raise TimeoutError(f"{binary} in {cwd}: waiting for {marker!r}")
            chunk = os.read(fd, 65536)
            if not chunk:
                raise RuntimeError(f"{binary} exited before {marker!r}")
            data += chunk
            # Answer Reedline's terminal queries even across read boundaries.
            for query, reply in ((b"\x1b[6n", b"\x1b[1;1R"), (b"\x1b[c", b"\x1b[?1;2c"),
                                 (b"\x1b[0c", b"\x1b[?1;2c")):
                if query in data:
                    os.write(fd, reply)
                    data = data.replace(query, b"")
            if b"Error:" in data:
                raise RuntimeError(f"{binary} reported an error in {cwd}")
        return (time.monotonic() - start) * 1000

    try:
        times = {"first": wait(PROMPT)}
        if not branch:
            return times
        if typing:
            # The result is not in the typed input, so echo cannot pass this test.
            os.write(fd, b"print (1700 + 29)")
            wait(branch)
            os.write(fd, b"\r")
            wait(b"1729\r")
            return
        times["git"] = wait(branch)
        data = b""
        start = time.monotonic()
        os.write(fd, b"print (1700 + 29)\r")
        wait(b"1729\r")
        data = data.split(b"1729", 1)[1]
        times["next"] = wait(PROMPT)
        times["next git"] = wait(branch)
        return times
    finally:
        os.close(fd)
        os.waitpid(pid, 0)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", default="nu")
    parser.add_argument("--compare", help="second Nu executable")
    parser.add_argument("--repo", type=Path, default=Path.cwd())
    parser.add_argument("--runs", type=int, default=15)
    parser.add_argument("--interval-ms", type=int, default=400)
    args = parser.parse_args()
    if args.runs < 1 or args.interval_ms < 0:
        parser.error("use positive runs and a nonnegative interval")
    repo = args.repo.resolve()
    name = subprocess.check_output(["git", "branch", "--show-current"], cwd=repo).strip()
    if not name:
        parser.error("use a repository with a checked-out branch")
    branch = b" on " + name
    cases = []
    for label, path in (("base", args.binary), ("other", args.compare)):
        if not path:
            continue
        binary = shutil.which(path)
        if not binary:
            parser.error(f"not executable: {path}")
        binary = str(Path(binary).absolute())
        version = subprocess.check_output([binary, "--version"], text=True).strip()
        print(f"{label}: {binary} ({version})", flush=True)
        for nested in (False, True):
            env = environment(binary, nested)
            measure(binary, env, nested, repo, branch, typing=True)
            for cwd in (HOME, repo):
                cases.append((label, binary, env, nested, cwd))

    results = defaultdict(list)
    last = 0
    for i in range(args.runs + 2):
        random.shuffle(cases)
        for label, binary, env, nested, cwd in cases:
            time.sleep(max(0, last + args.interval_ms / 1000 - time.monotonic()))
            last = time.monotonic()
            row = measure(binary, env, nested, cwd, branch if cwd == repo else None)
            if i >= 2:
                for key, value in row.items():
                    results[label, "nested" if nested else "login",
                            "repo" if cwd == repo else "home", key].append(value)

    print(f"Input checks passed. {args.runs} samples per case, milliseconds")
    print("shell  mode    cwd   metric      median    p90")
    for (label, mode, cwd, key), values in sorted(results.items()):
        p90 = sorted(values)[math.ceil(len(values) * 0.9) - 1]
        print(f"{label:5}  {mode:7} {cwd:5} {key:10} {statistics.median(values):7.1f} {p90:6.1f}")


if __name__ == "__main__":
    main()
