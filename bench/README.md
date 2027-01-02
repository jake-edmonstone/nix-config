# Benchmarks

Run these commands from the repository root. See [Configuration checks](../tests/README.md) for correctness tests.

## Nushell performance

Run manually on macOS with Python 3.11+, Git and the installed Home Manager
Nushell config. Use compatible Nu binaries and a checkout on a named branch.

```sh
python bench/nushell.py
python bench/nushell.py --binary /path/to/stock/nu --compare /path/to/patched/nu
```

Both binaries use the same installed config and plugins with history disabled.
Login shells start with a minimal environment. Nested shells inherit exports
from the corresponding binary's login shell. A separate input check types a
command before waiting for Git and checks its output after the redraw.

Times measure PTY output, not Rex rendering. **first** and **git** start at
process launch and end at the first λ and branch label respectively.
**next** and **next git** start when submitting a small print command and
measure the following prompt and branch. Each case gets two warmups, then
15 randomized rounds by default. Compare medians and p90 in the same run:
CPU idle time affects startup. Keep the minimum launch spacing
(`--interval-ms`, default 400) longer than the slowest case for fair comparisons.

## Neovim performance

Use Python 3, Git and the installed Nix editor. Lua is embedded at build
time. To compare a change before switching:

```sh
nix build .#nvim
python bench/nvim/run.py --suite startup --binary ./result/bin/nvim --files empty main.cpp main.typ --runs 12
```

Use `--quick` for a smoke test, `--help` for options and `--output FILE`
to save raw samples for a later `--compare FILE`. For a Tree-sitter cache
comparison, build `.#nvim-unoptimized` instead of `.#nvim` and compare
against the matching installed optimized build.

The runner prints its temporary workspace, isolates XDG directories, sets
NVIM_LOG_FILE, strips Rex tokens and uses disposable Git projects. Trash that
workspace after saving results. No timings are collected during normal editor use.

The runner randomly chooses which editor launches first, then reverses that
order for the next round of the same case. Use an even `--runs` count for
equal numbers of first launches. The console and JSON record the seed.
Use `--seed NUMBER` with the same cases and options to replay the order.

With `--binary`, the baseline is installed nvim and the candidate is that binary.
`--against REV` builds the revision's nvim package (including its locked plugins)
and compares it with the working flake or the supplied binary. This requires a
revision that exports `#nvim`. Only benchmark trusted revisions: Lua runs as you.
`--runs` counts measured rounds per case. Default startup discards one warmup
per editor and file, then reuses each editor's XDG cache (`startup.*`).
`--cold` selects startup and creates a fresh `XDG_CACHE_HOME` for every
launch (`cold.*`). The OS disk cache, XDG state and prebuilt Tree-sitter
cache are unaffected.
The paired column is the median of candidate minus baseline per round.
Positive means slower. A dash indicates insufficient data, not zero.
Check skips and pass counts. Historical reports don't enter paired results.
Use the same power mode and compare profiled runs only with other
`--profile` runs. Test the runner with `python -B -m unittest discover -s bench/nvim`.

### Suites

- `startup`: launch to the first scheduled VimEnter redraw marker, not
  language readiness or screen paint. Use `test.cpp` for a new file and
  `main.cpp` for an existing one.
- `readiness`: checks pairs, mini.files and mini.clue after early input.
  Misses count as measurements, not harness failures.
- `editing`: typing, scrolling, splits, bars and resource use. CPU and RSS
  exclude child processes.
- `navigation`: mini.files, Git hunks and pickers.
- `language`: Lua LSP readiness, completion, diagnostics and formatting.
- `custom`: prompts, mini.clue, Typst commands, Markdown and mocked Rex snapshots.

### MiniPick filtering

```sh
NVIM_LOG_FILE=/tmp/nvim-picker.log python3 -B bench/nvim/run.py --suite picker --against 9679d69 --runs 50 --seed 387
```

Each Lua, C++, Typst or mixed trial starts an empty editor with 400 synthetic
grep results. The initial screen has no grammar. Times run from replacing
the query through MiniPick matching, rendering and Neovim redraw, excluding
ripgrep, keyboard delivery and terminal paint.

- `cold`: first exposure to the target languages in this process, not cold disk
  caches. The old guard intentionally skips syntax here. First highlight query
  lookups are timed inside this measurement, not added to it.
- `warm`: fresh snippets after priming the highlight queries on both revisions.
- `cached`: refine the query without changing the visible snippets.
- `plain`: MiniPick's default renderer with icons on a different batch of rows.

The suite checks syntax extmarks and reports median/p95 across launches.
Use `--binary` alongside `--against` to test a specific candidate build.

### Interactive startup in Rex

Run with a local Rex server already running, Python 3.11+, Git and macOS
`trash`. This opt-in benchmark is not part of the Nix checks. It creates a
temporary session, relays terminal traffic through Rex, and closes the session
and trashes its isolated fixture and XDG directories on completion or failure.

```sh
python -B bench/nvim/rex.py --runs 10 --output /tmp/rex-before.json
python -B bench/nvim/rex.py --binary ./result/bin/nvim --compare /tmp/rex-before.json
python -B bench/nvim/rex.py --files main.typ --delays 0 10 20 100
```

Each file/delay combination gets one discarded warmup. Rows show median/p95
milliseconds for `empty`, `main.typ` and `main.cpp` at 0 and 100 ms by default.
The probe expects this config's NORMAL and INSERT labels and synchronized draws.

- `frame`: launch to Rex acknowledging the first completed NORMAL redraw, not physical display time.
- `insert`: launch to InsertCharPre for the Z in the injected `iZ`, including the requested delay.
- `input`: actual send to InsertCharPre, excluding the delay.
- `feedback`: actual send to observing INSERT in the terminal output.

Use the same files, delays and machine load for comparisons. This measures
editor startup in an existing terminal, not tab creation or shell startup.

### Focused profiling

Choose a probe with `--suite NAME`:

- `scale`: isolates Ctrl-N fallback for the prefix `seq` with 1/10/30/100
  listed buffers. Times until the next timer callback (1 ms minimum), not
  rendered pixels. Large repetitive notes stress scanning. Set `BENCH_NOTES`
  to a trusted directory of 9+ Typst notes to use copies instead. Copies
  remain in the private benchmark workspace. Each copy gets one unique match.
- `bars`: compares the custom tabline with mini.tabline's default formatter
  and no tabline. Forces redraws, not a measure of real redraw frequency.
- `brackets`: samples actual brackets in trusted read-only files. The event
  metric excludes positioning. Optionally set `BENCH_MATCHPAREN` to a trusted
  local matchparen.nvim checkout to run it after the native controls.
- `churn`: cycles five generated documents 60 times, keeping one buffer
  attached. Checkpoints include editor RSS, Lua heap, clients and autocmds.
  JSON includes LSP requests (not notifications) and autocmd growth.
- Live preview: for `--suite writing --files paper.typ --runs 1`, set
  `BENCH_PREVIEW=follow` or `fixed` and `BENCH_BROWSER` to a Chromium executable.
  Requires Python Playwright and local sockets. Renderer task duration includes
  300 ms of settling, excludes server and GPU work and is not battery usage.

Use `--suite styles --files path/to/notes.typ` to compare six views of a
trusted document before and after disabling semantic tokens. Files open
read-only with modelines disabled. JSON reports include changed characters
by line and byte column, so keep the results private.

### Writing

```sh
python -B bench/nvim/run.py --suite writing
```

The generated fixtures are `paper.typ` (prose and math) and `program.cpp`.
The suite waits for Tinymist or clangd to return document symbols, types at
80 ms intervals, verifies the resulting text, and scrolls by half pages.
`key_redraw` measures input enqueue through the first TextChangedI/P redraw,
not terminal paint. `menu` polls popup visibility every 5 ms for up to one
second after the final key; check the pass count alongside successful timings.
`request` measures completed LSP completion requests, not menu latency.
CPU and resident memory cover Neovim only, excluding language servers.
The suite does not launch Typst preview.

Set `BENCH_COMPLETION_DELAY` to override mini.completion's delay in milliseconds
for the writing suite only (including zero).

`typing_requests` and `menu_requests` count completion requests started during
continuous typing and isolated popup trials respectively, including canceled
requests. Compare counts within a language: the typing samples differ in length.

Set `BENCH_HIGHLIGHT` to `baseline`, `tokens`, `treesitter`, or `injections`
to leave highlighting intact or disable the named layer after LSP warmup.
Compare separate runs. The JSON includes `changed_text` (concatenated visible
characters whose screen attributes changed) and cell counts. This samples
the first viewport only; neither fixture exercises embedded languages.
The newline probe alternates the configured indent expression and an empty
expression at the same positions. It times `normal! ox` plus redraw, not
just indentation. Matching space counts here do not imply equivalent
indentation for nested markup or complex C++ constructs.

### Terminal and query probes

Use `python -B bench/terminal.py` with one of these flags. Pass `--binary`
to test a different editor.

- `--queries`: first lookup per native parser/query in each fresh process,
  plus repeated lookups. Includes discovery and compilation, not execution
  on a document. Some built-in queries may already be cached by startup.
- `--terminal`: briefly takes over the current TTY. Compares headless,
  simulated PTY and real TTY launches with and without user config. Only add
  `--resume` in a **disposable Rex session**: this exercises real OSC resume
  registration. All other runs strip the token. One warmup is excluded.
  Local times end at Neovim's scheduled redraw, not rendered pixels; simulated
  times include trace logging and delivery of the PTY marker. Check terminal
  dimensions in the JSON before comparing. Headless has no terminal negotiation.

### Additional run.py options

- `reuse`: opens a second copy of each fixture in-process and checks the first
  two Mini.ai `g[f` jumps to enclosing C++ functions. Excludes asynchronous language server readiness.
- `stress`: compares long-line scroll and bracket redraws across 2,300-line
  fixtures, one setting at a time. Baseline is repeated to expose warmup.
  Measures synchronous work, not delayed callbacks or terminal paint. Turning
  off wrap changes how much text fits. RSS and CPU exclude child processes.
- `--pre-cmd`: applies an early Ex command to the candidate only, with the same
  installed binary on both sides by default. Use trusted commands only. The
  readiness suite's `insert_enter` measures PTY write to InsertEnter, not echo.
