"""Measure interactive Neovim startup through a disposable local Rex terminal."""
import argparse
import json
import os
import pty
import select
import shutil
import subprocess
import sys
import tempfile
import termios
import time
import traceback
import tty
from pathlib import Path

from bench_nvim import SIZE, fixture, report

REX = ["rex", "--autostart=false", "session"]
ACK = b"\x1b[0n"
FRAME_END = b"\x1b[?2026l"
STAMP = (
    "autocmd InsertCharPre * ++once lua local s,u=vim.uv.gettimeofday(); "
    "vim.fn.writefile({string.format('%.0f',s*1e6+u)},vim.env.BENCH_STAMP)"
)


def write(fd, data):
    while data:
        data = data[os.write(fd, data):]


def interact(master, proc, stamp, delay, start):
    """Relay terminal traffic, including negotiation at startup and shutdown."""
    screen = bytearray()
    reply = bytearray()
    phase = "NORMAL frame"
    deadline = time.monotonic() + 10
    while proc.poll() is None:
        now = time.monotonic()
        if now >= deadline:
            raise TimeoutError(f"waiting for {phase}")
        timeout = deadline - now
        if phase == "delay":
            timeout = max(0, send_at - now)
            if not timeout:
                sent = time.time_ns()
                write(master, b"iZ")
                screen.clear()
                phase = "INSERT feedback"
                continue
        ready, _, _ = select.select([0, master], [], [], timeout)
        if 0 in ready:
            data = os.read(0, 65536)
            if not data:
                raise EOFError("Rex terminal closed")
            if phase == "Rex acknowledgement":
                # Retain partial replies until the status response is complete.
                reply.extend(data)
                if ACK in reply:
                    frame = time.time_ns()
                    send_at = time.monotonic() + delay / 1000
                    phase = "delay"
                    write(master, reply.replace(ACK, b"", 1))
            else:
                write(master, data)
        if master not in ready:
            continue
        data = os.read(master, 65536)
        if not data:
            break
        write(1, data)
        screen.extend(data)
        if phase == "NORMAL frame" and b"NORMAL" in screen and FRAME_END in screen[screen.index(b"NORMAL"):]:
            # DSR asks Rex to acknowledge all preceding terminal output.
            write(1, b"\x1b[5n")
            phase = "Rex acknowledgement"
        elif phase == "INSERT feedback" and b"INSERT" in screen and stamp.exists():
            feedback = time.time_ns()
            inserted = int(stamp.read_text()) * 1000
            phase = "exit"
            write(master, b"\x1b:qa!\r")
    if phase != "exit" or proc.wait(timeout=3):
        raise RuntimeError(f"Neovim exited during {phase}: {bytes(screen[-240:])!r}")
    return {"frame": (frame - start) / 1e6, "insert": (inserted - start) / 1e6,
            "input": (inserted - sent) / 1e6, "feedback": (feedback - sent) / 1e6}


def trial(root, binary, file, delay, index):
    stamp = root / f"stamp-{index}"
    env = dict(os.environ, NVIM_LOG_FILE=str(root / "nvim.log"), BENCH_STAMP=str(stamp))
    for key in ("OSC7577_TOKEN", "NVIM", "NVIM_APPNAME", "NVIM_LISTEN_ADDRESS"):
        env.pop(key, None)
    for key in ("DATA", "CACHE", "STATE", "CONFIG"):
        env[f"XDG_{key}_HOME"] = str(root / key.lower())
    cmd = [binary, "-n", "-i", "NONE", "--cmd", STAMP]
    if file != "empty":
        cmd.append(file)
    master, slave = pty.openpty()
    try:
        termios.tcsetwinsize(slave, SIZE)
        start = time.time_ns()
        proc = subprocess.Popen(cmd, stdin=slave, stdout=slave, stderr=slave, cwd=root / "fixture", env=env)
        os.close(slave)
        slave = None
        try:
            return interact(master, proc, stamp, delay, start)
        finally:
            if proc.poll() is None:
                proc.kill()
                proc.wait()
    finally:
        if slave is not None:
            os.close(slave)
        os.close(master)


def worker():
    root = Path.cwd()
    original = termios.tcgetattr(0)
    try:
        opts = json.loads((root / "options").read_text())
        tty.setraw(0)
        rows = []
        index = 0
        for iteration in range(opts["runs"] + 1):
            for delay in opts["delays"]:
                for file in opts["files"]:
                    index += 1
                    metrics = trial(root, opts["binary"], file, delay, index)
                    if iteration:
                        prefix = f"{file}.{delay}ms."
                        rows.append({"mode": "nvim", "metrics": {prefix + k: [v] for k, v in metrics.items()}})
        result = {"modes": ["nvim"], "options": opts, "runs": rows}
    except Exception:
        result = {"error": traceback.format_exc()}
    finally:
        termios.tcsetattr(0, termios.TCSANOW, original)
    (root / "pending").write_text(json.dumps(result))
    (root / "pending").rename(root / "result")


def run(opts):
    root = Path(tempfile.mkdtemp(prefix="nvim-rex-", dir="/tmp"))
    try:
        fixture(root / "fixture")
        (root / "options").write_text(json.dumps(opts))
        session = subprocess.check_output([
            *REX, "new", root.name, "--cwd", root, "--shell=none", "--", sys.executable,
            "-B", Path(__file__).resolve(), "--worker",
        ], text=True).strip()
        try:
            count = (opts["runs"] + 1) * len(opts["files"]) * len(opts["delays"])
            deadline = time.monotonic() + 20 + count * (2 + max(opts["delays"]) / 1000)
            while not (root / "result").exists():
                if time.monotonic() >= deadline:
                    raise SystemExit("Rex benchmark worker timed out")
                time.sleep(0.1)
            result = json.loads((root / "result").read_text())
            if "error" in result:
                raise SystemExit(result["error"])
            return result
        finally:
            subprocess.run([*REX, "kill", session], check=True)
    finally:
        subprocess.run(["trash", root], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runs", type=int, default=10)
    parser.add_argument("--delays", nargs="+", type=int, default=[0, 100])
    parser.add_argument("--files", nargs="+", choices=["empty", "main.typ", "main.cpp"],
                        default=["empty", "main.typ", "main.cpp"])
    parser.add_argument("--binary", default="nvim")
    parser.add_argument("--output", type=Path)
    parser.add_argument("--compare", type=Path)
    args = parser.parse_args()
    binary = shutil.which(args.binary)
    if not binary or args.runs < 1 or not all(0 <= d <= 5000 for d in args.delays):
        parser.error("expected an executable editor, positive runs and delays of 0-5000 ms")
    previous = json.loads(args.compare.read_text()) if args.compare else {}
    data = run(dict(binary=os.path.abspath(binary), runs=args.runs, files=args.files, delays=args.delays))
    if args.output:
        args.output.write_text(json.dumps(data, indent=2) + "\n")
    report(data, previous)


if __name__ == "__main__":
    if sys.argv[1:] == ["--worker"]:
        worker()
    else:
        main()
