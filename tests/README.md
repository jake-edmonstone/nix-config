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
  completion menu and acceptance, diagnostics, StyLua and Conform. The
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
