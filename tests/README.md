# Configuration Checks

Run from the repository root. The Lua tests use the Neovim plugins already
installed under its data directory; they do not install or update plugins.

```sh
PYTHONDONTWRITEBYTECODE=1 python -m unittest discover -s tests -p 'test_*.py' -v
NVIM_LOG_FILE=/tmp/nvim-upstream-test.log nvim-old --clean --headless -i NONE -n -l tests/test_nvim_upstream.lua "$PWD"
NVIM_LOG_FILE=/tmp/nvim-mini-files-test.log nvim --clean --headless -i NONE -n -l tests/test_mini_files_git.lua "$PWD"
NVIM_LOG_FILE=/tmp/nvim-mini-files-old.log nvim-old --clean --headless -i NONE -n -l tests/test_mini_files_git.lua "$PWD" nvim-old
NVIM_LOG_FILE=/tmp/nvim-navigation-test.log nvim-old --headless -i NONE -n '+luafile tests/test_nvim_windows.lua'
XDG_DATA_HOME="$(mktemp -d)" XDG_CACHE_HOME="$(mktemp -d)" XDG_STATE_HOME="$(mktemp -d)" NVIM_LOG_FILE=/tmp/nvim-test.log nvim --headless -i NONE -n '+luafile tests/test_nvim.lua' +qa!
XDG_DATA_HOME="$(mktemp -d)" XDG_CACHE_HOME="$(mktemp -d)" XDG_STATE_HOME="$(mktemp -d)" NVIM_LOG_FILE=/tmp/nvim-restart.log nvim --headless -i NONE -n '+luafile tests/test_nvim_restart.lua' +qa!
```

The Python tests check Fish's limit handling, the empty-course safety guard,
and assignment generation/Rex launching with a stub CLI. They never edit real
coursework or create live Rex sessions. Temporary fixtures go to Trash.

The mini.files test checks rendered status placement/colors, directory
aggregation, asynchronous/cache behavior, symlinks, and an actual rename.
The other Lua test covers native clipboard/spelling, snippet jumps and fallback,
multicursor-aware Ctrl-L and unlimited sticky context. The window integration
test loads real LazyVim and executes native Q and Ctrl-L/Ctrl-H keypresses,
without any multiplexer navigation plugin.

The default config test checks filetype cleanup, LSP configuration merging, prompt
substitution, mappings, optional plugins, Typst commands and both bars.
The restart test repeats Typst FileType setup and cleanup before deferred plugins
run, without actually restarting the terminal.

## Neovim performance

Run from the repo with the installed Nix wrappers, Python 3 and Git. The default
editor embeds its Lua configuration. Build changes with `nix build .#nvim`
and use `./result/bin/nvim` for the Lua checks before switching.
LazyVim needs the existing LazyVim plugins and
parsers. Use `--modes nvim` to avoid copying them.

```sh
python tests/bench_nvim.py --quick
python tests/bench_nvim.py --output /tmp/nvim-before.json
# After changing the default config:
python tests/bench_nvim.py --compare /tmp/nvim-before.json
python tests/bench_nvim.py --suite startup --runs 11 --modes clean nvim
python tests/bench_nvim.py --suite startup --against HEAD --profile
python tests/bench_nvim.py --suite startup --binary ./result/bin/nvim
python tests/bench_nvim.py --suite readiness --runs 5
```

The runner prints its temporary workspace. It copies configs, disables Lazy
installation, isolates XDG directories, sets NVIM_LOG_FILE, strips Rex tokens
and uses disposable Git projects. Trash that workspace after saving any
results you want. LazyVim copies can take hundreds of MB. No timings are
collected during normal editor use.

Both A/B flags interleave baseline and candidate in randomized order each round.
With `--binary`, the baseline is installed nvim and the candidate is that binary.
`--against REV` builds the revision's nvim package (including its locked plugins)
and compares it with the working flake or the supplied binary. This requires a
revision that exports `#nvim`. Only benchmark trusted revisions: Lua runs as you.
`--runs` sets rounds per case. Startup includes one isolated-cache round.

`--profile` adds startup traces in the workspace and timings from launch to the
driver (wrapper plus early Neovim), driver to VimEnter, and VimEnter to scheduled
redraw. PTY delivery is only included in the overall time. Compare profiled
runs with other profiled runs because tracing adds overhead.

- **startup**: process launch to a terminal marker after the first scheduled
  VimEnter redraw at 132x38. Not full language readiness or real Rex paint
  time. The first run per file gets an isolated cache, not a cold disk.
  Full runs include directories, multiple files, large Lua, Nix, Typst,
  Markdown, Python, C++, HTML, TypeScript and Lean (local toolchain only).
- **editing**: typing and undo, scroll, multicursors, splits, large scratch
  buffers, statusline/tabline evaluation, Lua heap, editor RSS and process
  CPU over half-second waits. Child processes are excluded. Short waits can
  include deferred setup and are not steady-state battery measurements.
- **navigation**: mini.files with Git and symlinks, hunks, Snacks and Trouble.
- **language**: Lua server readiness after the initial 120 ms delay, requests,
  completion menu and acceptance, diagnostics, StyLua and Conform. For repeated
  menus, LspRequest events split the time before sending, waiting for a reply,
  and observing the popup (5 ms polling). These are client-observed durations,
  not server CPU times. The
  1,000-item Tab test isolates the default config mapping, not end-to-end completion.
- **custom**: prompt cancellation, which-key, native Typst commands, first
  Markdown decorations and mocked Rex snapshot logic (no actual session I/O).
- **readiness**: default config and its A/B baseline only. Fresh PTYs receive
  `i(`, Space-o or Space at 50, 150 and 250 ms after the marker. Pass counts
  reflect the pair, mini.files or which-key visible 600 ms after the input
  target. Misses are measurements, not harness errors.

Compare medians across repeated runs on the same machine and power mode.
Quick runs are smoke tests, not reliable tail estimates. JSON includes raw
samples, skips, errors and editor versions. A dash means no observation,
not zero. Inspect skips before comparing; the LazyVim Blink popup may
time out under simulated input. The before column uses only prior nvim data.

### Focused profiling

Run these probes with the packaged editor on PATH. All use disposable PTYs:

```sh
NVIM_LOG_FILE=/tmp/nvim-scale.log python -B tests/bench_nvim.py --suite scale --runs 1
NVIM_LOG_FILE=/tmp/nvim-bars.log python -B tests/bench_nvim.py --suite bars --runs 1
NVIM_LOG_FILE=/tmp/nvim-brackets.log python -B tests/bench_nvim.py --suite brackets --files notes.typ main.cpp
NVIM_LOG_FILE=/tmp/nvim-loader.log python -B tests/bench_nvim.py --suite startup --files empty main.typ main.cpp --pre-cmd 'lua vim.loader.enable=function() end'
NVIM_LOG_FILE=/tmp/nvim-churn.log python -B tests/bench_nvim.py --suite churn --runs 1
```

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

Run the writing suite with the packaged Neovim on PATH:

```sh
NVIM_LOG_FILE=/tmp/nvim-writing.log python -B tests/bench_nvim.py --suite writing
NVIM_LOG_FILE=/tmp/nvim-writing.log python -B tests/bench_nvim.py --suite writing --files paper.typ --quick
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
for the writing suite only (including zero). For example, in Fish:

```fish
for ms in 0 5 10 15 30
    env BENCH_COMPLETION_DELAY=$ms NVIM_LOG_FILE=/tmp/nvim-writing.log python -B tests/bench_nvim.py --suite writing --runs 1 --output /tmp/writing-$ms.json
end
```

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

These tests use the installed editor. To exercise a new package exclusively,
prepend its bin directory to PATH (e.g. `env PATH="$PWD/result/bin:$PATH" python ...`
in a POSIX shell). The terminal runner also accepts `--binary` directly.

```sh
python -B tests/bench_terminal.py --queries
python -B tests/bench_terminal.py --terminal
python -B tests/bench_nvim.py --suite reuse
python -B tests/bench_nvim.py --suite stress
python -B tests/bench_nvim.py --suite startup --files empty test.cpp main.typ --runs 10
python -B tests/bench_nvim.py --suite startup --files main.lua --pre-cmd 'let g:loaded_matchparen = 1'
```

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
- `reuse`: opens a second copy of each fixture in-process and checks the first
  two C++ function jumps. Excludes asynchronous language server readiness.
- `stress`: compares long-line scroll and bracket redraws across 2,300-line
  fixtures, one setting at a time. Baseline is repeated to expose warmup.
  Measures synchronous work, not delayed callbacks or terminal paint. Turning
  off wrap changes how much text fits. RSS and CPU exclude child processes.
- `--pre-cmd`: applies an early Ex command to the candidate only, with the same
  installed binary on both sides by default. Use trusted commands only. The
  readiness suite's `insert_enter` measures PTY write to InsertEnter, not echo.
