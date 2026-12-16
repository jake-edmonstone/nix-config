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

## Neovim performance

Run from the repo with the installed Nix wrappers, Python 3 and Git. No switch
is needed for Lua edits. LazyVim needs the existing LazyVim plugins and
parsers. Use `--modes nvim` to avoid copying them.

```sh
python3 tests/bench_nvim.py --quick
python3 tests/bench_nvim.py --output /tmp/nvim-before.json
# After changing the default config:
python3 tests/bench_nvim.py --compare /tmp/nvim-before.json
python3 tests/bench_nvim.py --suite startup --runs 11 --modes clean nvim
```

The runner prints its temporary workspace. It copies configs, disables Lazy
installation, isolates XDG directories, sets NVIM_LOG_FILE, strips Rex tokens
and uses disposable Git projects. Trash that workspace after saving any
results you want. LazyVim copies can take hundreds of MB. No timings are
collected during normal editor use.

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

Compare medians across repeated runs on the same machine and power mode.
Quick runs are smoke tests, not reliable tail estimates. JSON includes raw
samples, skips, errors and editor versions. A dash means no observation,
not zero. Inspect skips before comparing; the LazyVim Blink popup may
time out under simulated input. The before column uses only prior nvim data.
