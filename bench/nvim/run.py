"""Compare configured and clean Neovim in disposable PTYs."""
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
ROOT = HERE.parent.parent
SUITES = ("startup", "editing", "navigation", "language", "custom", "readiness")
PROBES = {"pairs": b"i(", "files": b" e", "clue": b" "}
# test.cpp deliberately uses BufNewFile. main.ts has no packaged parser or language server.
FILES = ("", ".", "main.lua", "flake.nix", "main.typ", "main.py", "main.cpp",
         "main.md", "main.html", "main.ts", "test.cpp", "Main.lean", "large.lua", "multi")
SIZE = (38, 132)
LEAN = next(Path.home().glob(".elan/toolchains/*/bin/lean"), None)


def writing_fixture(path):
    typ = ['#set heading(numbering: "1.")', "= Introduction <intro>", "A result follows.", "$ x + y $", "#rect()"]
    cpp = ["struct Point { int value; };", "int example(Point p) {", "  int result = 0;",
           "  result += p.value;", "  return result;", "}"]
    for i in range(100):
        typ.extend([f"== Example {i} <example-{i}>", "",
                    "Consider the following sequence of functions. " * 4 + "See @intro.",
                    "$ sum_(k=1)^n k = (n (n+1))/2, quad f(x) = integral_0^x t^2 dif t $",
                    "#emph[Proof.] The result follows by induction.", ""])
    for i in range(300):
        cpp.extend([f"int compute{i}(Point p) {{", "  int total = 0;",
                    "  for (int i = 0; i < p.value; ++i) {", "    total += i;", "  }",
                    "  return total;", "}"])
    (path / "paper.typ").write_text("\n".join(typ) + "\n")
    (path / "program.cpp").write_text("\n".join(cpp) + "\n")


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
    lines = "local function example() return math.sqrt(4) end\n" + "".join(
        f"function sample{i}() return {i} end\n" for i in range(499))
    (path / "main.lua").write_text("".join(
        "-- original\n" if i % 10 == 5 else line
        for i, line in enumerate(lines.splitlines(True))))
    git("add", ".")
    git("-c", "user.name=Benchmark", "-c", "user.email=bench@example.invalid",
        "commit", "--no-gpg-sign", "-qm", "fixture")
    for i in range(20):
        (path / "tree" / f"item{i:03}.txt").write_text("modified\n")
        (path / "tree" / f"link{i}").symlink_to("../main.lua")
        (path / "tree" / f"{i}.ignore").touch()
    (path / "tree/item390.txt").rename(path / "new.txt")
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


def build_editor(flake):
    return subprocess.check_output(
        ["nix", "build", "--no-link", "--print-out-paths", "--no-write-lock-file", flake + "#nvim"],
        cwd=ROOT, text=True, env=dict(os.environ, NVIM_LOG_FILE="/tmp/nvim-bench-build.log")
    ).strip() + "/bin/nvim"


def prepare(root, mode):
    base = root / mode
    base.mkdir()
    fixture(base / "project")


def trial(base, suite, file, n, cold, binary=None, profile=False, probe=None, delay=0, pre_cmd=None):
    mode = "nvim" if base.name == "baseline" else base.name
    env = os.environ.copy()
    for key in ("BENCH_LOCAL", "BENCH_PROBE", "BENCH_PROFILE"):
        env.pop(key, None)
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
    cmd = [binary or "nvim"]
    if suite == "picker":
        env["BENCH_PICKER"], file = file, ""
    if probe:
        env.update(BENCH_PROBE=probe, BENCH_DELAY=str(delay))
    if profile:
        env["BENCH_PROFILE"] = "1"
        cmd.extend(["--startuptime", str(out.with_suffix(".log"))])
    if mode == "clean":
        cmd.append("--clean")
    if suite in ("styles", "brackets"):
        cmd.extend(["-R", "--cmd", "set nomodeline"])
    if pre_cmd:
        cmd.extend(["--cmd", pre_cmd])
    cmd += ["-n", "-i", "NONE", "--cmd", "lua dofile(vim.env.BENCH_DIR .. '/driver.lua')"]
    cmd += ["main.lua", "main.typ", "main.md"] if file == "multi" else ([file] if file else [])
    master, slave = pty.openpty()
    fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", *SIZE, 0, 0))
    start = time.perf_counter()
    if profile:
        env["BENCH_START"] = str(time.time_ns() // 1000)
    proc = subprocess.Popen(cmd, stdin=slave, stdout=slave, stderr=slave,
                            env=env, cwd=base / "project", start_new_session=True)
    os.close(slave)
    ready = None
    send_at = None
    sent_us = None
    tail = b""
    try:
        while True:
            if ready is not None and proc.poll() is not None:
                break
            if time.perf_counter() - start > (10 if suite == "startup" else 45):
                raise TimeoutError(tail[-400:])
            timeout = 0.1
            if send_at is not None:
                remaining = send_at - time.perf_counter()
                if remaining <= 0:
                    sent_us = time.time_ns() // 1000
                    os.write(master, PROBES[probe])
                    send_at = None
                else:
                    timeout = min(timeout, remaining)
            if select.select([master], [], [], timeout)[0]:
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
                    if probe:
                        send_at = time.perf_counter() + delay / 1000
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
    if sent_us is not None and result.get("insert_us"):
        result["metrics"][f"insert_enter.{delay}"] = [(result["insert_us"] - sent_us) / 1000]
    if result.get("error") or re.search(r"E\d+:|Lua callback:|stack traceback:", result["messages"]):
        raise RuntimeError(result)
    if suite == "startup":
        name = ("cold." if cold else "startup.") + ("directory" if file == "." else file or "empty")
        result["metrics"][name] = [ready]
        if profile:
            result["trace"] = str(out.with_suffix(".log"))
            for key, value in result["phases"].items():
                result["metrics"][name + "." + key] = [value]
    return result


def launch_orders(modes, rounds, rng, warmup=False):
    if warmup:
        yield False, rng.sample(modes, len(modes))
    # Randomize each two-round block, then reverse it to balance launch position.
    for i in range(0, rounds, 2):
        order = rng.sample(modes, len(modes))
        yield True, order
        if i + 1 < rounds:
            yield True, order[::-1]


def paired_deltas(rows, reference):
    # One vote per complete round, even if a trial records many keystrokes.
    pairs = {}
    for row in rows:
        if "round" not in row:
            continue
        pair = pairs.setdefault(row["round"], {})
        pair[row["mode"]] = row["metrics"]
    deltas = {}
    for pair in pairs.values():
        before, after = pair.get(reference, {}), pair.get("nvim", {})
        for key in before.keys() & after.keys():
            if not before[key] or not after[key] or key.startswith("ready.") or key.endswith(".visible_ratio"):
                continue
            delta = statistics.median(after[key]) - statistics.median(before[key])
            deltas.setdefault(key, []).append(delta)
    return deltas


def report(data, previous):
    groups = {}
    for label, doc in (("before", previous), ("", data)):
        for row in doc.get("runs", []):
            mode = row["mode"]
            if label and mode not in ("nvim", "lab"):
                continue
            for key, values in row["metrics"].items():
                groups.setdefault(key, {}).setdefault(label or mode, []).extend(values)
    modes = (["before"] if previous else []) + list(data["modes"])
    reference = "baseline" if "baseline" in data["modes"] else "clean"
    deltas = paired_deltas(data["runs"], reference)
    columns = modes.copy()
    if deltas:
        print(f"Paired median = nvim minus {reference} (complete rounds in parentheses)")
        columns.append("paired median (n)")
    print("median / p95 (ms unless labeled)".ljust(40), *(m.rjust(17) for m in columns))
    for key, g in sorted(groups.items()):
        cells = []
        for mode in modes:
            v = sorted(g.get(mode, []))
            if (key.startswith("ready.") or key.endswith(".visible_ratio")) and v:
                cells.append(f"{sum(v)}/{len(v)} passed")
            else:
                cells.append(f"{statistics.median(v):.3f}/{v[math.ceil(.95*len(v))-1]:.3f}" if v else "-")
        if deltas:
            values = deltas.get(key, [])
            cells.append(f"{statistics.median(values):+.3f} ({len(values)})" if len(values) >= 2 else "-")
        print(key.ljust(40), *(s.rjust(17) for s in cells))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--suite", choices=(*SUITES, "stress", "reuse", "writing", "styles", "scale", "brackets", "bars", "churn", "picker"))
    p.add_argument("--quick", action="store_true")
    p.add_argument("--cold", action="store_true",
                   help="run startup with a fresh XDG cache per launch (OS disk cache is unchanged)")
    p.add_argument("--seed", type=int, help="replay a recorded launch order")
    p.add_argument("--runs", type=int)
    p.add_argument("--compare", type=Path)
    p.add_argument("--output", type=Path)
    p.add_argument("--modes", nargs="+", choices=["clean", "nvim"])
    p.add_argument("--against", metavar="REV")
    p.add_argument("--binary", type=Path)
    p.add_argument("--pre-cmd", help="early Ex command for the candidate only")
    p.add_argument("--files", nargs="+", help="fixture names or existing Typst paths for styles")
    p.add_argument("--profile", action="store_true")
    args = p.parse_args()
    if args.cold:
        if args.suite not in (None, "startup"):
            p.error("--cold only applies to startup")
        args.suite = "startup"
    if args.modes and len(set(args.modes)) != len(args.modes):
        p.error("each mode can only be specified once")
    if args.seed is None:
        args.seed = random.getrandbits(32)
    if args.suite in ("stress", "reuse", "writing", "scale", "bars", "churn", "picker") and not (args.against or args.binary or args.pre_cmd):
        args.modes = args.modes or ["nvim"]
    ab = args.against or args.binary or args.pre_cmd
    writing = ("paper.typ", "program.cpp")
    if args.suite in ("styles", "brackets"):
        if ab or args.modes or not args.files:
            p.error("document probes require --files and the default editor")
        args.files = [str(Path(f).resolve()) for f in args.files]
        suffixes = (".typ", ".cpp") if args.suite == "brackets" else (".typ",)
        if not all(f.endswith(suffixes) and Path(f).is_file() for f in args.files):
            p.error("expected existing files: " + str(suffixes))
        args.modes = ["nvim"]
        args.runs = args.runs or 1
    elif args.files:
        allowed = {"startup": (*FILES[1:], "empty"), "writing": writing}.get(args.suite, ())
        if not all(f in allowed for f in args.files):
            p.error("choose --suite startup or writing and valid fixture names")
    if ab and args.modes:
        p.error("A/B comparisons use the default nvim config only")
    if args.runs is not None and args.runs < 1:
        p.error("--runs must be positive")
    if args.binary:
        args.binary = str(args.binary.absolute())
        if not shutil.which(args.binary):
            p.error("not executable: " + args.binary)
    if args.against:
        args.against = subprocess.check_output(
            ["git", "rev-parse", "--verify", "--end-of-options", args.against + "^{commit}"],
            cwd=ROOT, text=True).strip()
        baseline = build_editor(f"git+{ROOT.as_uri()}?rev={args.against}")
        args.binary = args.binary or build_editor(".")
    else:
        baseline = shutil.which("nvim")
    args.modes = ["baseline", "nvim"] if ab else args.modes or (
        ["nvim"] if args.suite == "readiness" else ["clean", "nvim"])
    previous = json.loads(args.compare.read_text()) if args.compare else {}
    root = Path(tempfile.mkdtemp(prefix="nvim-bench-", dir="/tmp"))
    output = args.output or root / "results.json"
    print("Workspace:", root, "Report:", output, flush=True)
    print("Launch seed:", args.seed, flush=True)
    for mode in args.modes:
        prepare(root, mode)
        if args.suite in ("writing", "scale", "churn"):
            writing_fixture(root / mode / "project")
    binaries = {"baseline": baseline, "nvim": args.binary}
    data = dict(modes=args.modes, platform=platform.platform(), size=SIZE, quick=args.quick,
                nvim_path=os.path.realpath(args.binary or baseline) if args.binary or baseline else None,
                revision=subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
                against=args.against, baseline=baseline, binary=args.binary, pre_cmd=args.pre_cmd,
                profile=args.profile, cold=args.cold, seed=args.seed, runs=[], errors=[])
    rng = random.Random(args.seed)
    round_id = 0
    for suite in ([args.suite] if args.suite else SUITES):
        files = (FILES[:5] if args.quick else FILES) if suite == "startup" else ("main.lua",)
        if suite == "picker":
            files = ("lua", "cpp", "typst", "mixed")
        if suite == "stress":
            files = ("main.cpp", "main.lua", "main.typ", "main.md")
        if suite == "reuse":
            files = ("main.cpp", "main.lua", "main.typ", "flake.nix")
        if suite in ("writing", "churn"):
            files = writing
        if suite == "scale":
            files = ("paper.typ",)
        if args.files:
            files = ["" if f == "empty" else f for f in args.files]
        cases = [(file, None, 0) for file in files]
        if suite == "readiness":
            cases = [("", probe, delay) for probe in PROBES for delay in (50, 150, 250)]
        for file, probe, delay in cases:
            if file == "Main.lean" and not LEAN:
                print("Skipping Lean: no local toolchain")
                continue
            print(suite, probe or file or "empty", delay if probe else "", flush=True)
            rounds = args.runs or ((4 if args.quick else 16) if suite == "startup" else (1 if args.quick else 3))
            active = [m for m in args.modes if not probe or m != "clean"]
            if not active:
                continue
            # Prime the shared cache once per mode. Discard this launch so
            # startup.* never includes a cache miss from the first invocation.
            warmup = suite == "startup" and not args.cold
            for measured, order in launch_orders(active, rounds, rng, warmup):
                if measured:
                    round_id += 1
                for position, mode in enumerate(order, 1):
                    try:
                        row = trial(root / mode, suite, file, 5 if args.quick else 30,
                                    args.cold, binaries.get(mode),
                                    args.profile and suite == "startup", probe, delay,
                                    args.pre_cmd if mode == "nvim" else None)
                        if not measured:
                            continue
                        data["runs"].append(dict(mode=mode, suite=suite, round=round_id,
                                                 position=position, file=file, **row))
                        if row["skipped"]:
                            print(mode, row["skipped"], flush=True)
                    except Exception as e:
                        phase = f"round {round_id}" if measured else "warmup"
                        error = f"{phase} {mode} {suite} {file}: {str(e)[-600:]}"
                        print(error, flush=True)
                        data["errors"].append(error)
                        continue
            output.write_text(json.dumps(data, indent=2))
    report(data, previous)
    if data["errors"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
