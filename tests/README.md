# Configuration Checks

On Apple Silicon Macs, run `nix flake check` to test the Nix-built editor and
configuration in isolated build directories. The Neovim check compares query
results with stock Tree-sitter and checks tool availability on a minimal PATH.
The Sioyek check verifies the app includes its shaders, configs and tutorial.

Run individual checks from the repository root with the installed Nix-wrapped
Neovim. To test a newly built editor first, run `nix build .#nvim` and prepend
`"$PWD/result/bin"` to `PATH` in the test shell.

```sh
# Formatting of Nix and Neovim configuration
nix build --no-link .#checks.aarch64-darwin.formatting
# Timewarrior menu behavior and dashboard calendar calculations
nix build --no-link .#checks.aarch64-darwin.timewarrior
PYTHONDONTWRITEBYTECODE=1 python -m unittest discover -s tests -p 'test_*.py' -v
# Use a fresh home for each editor process in a POSIX shell.
test_editor() (
  HOME="$(mktemp -d /tmp/nvim-test.XXXXXXXX)" || exit 1
  export HOME
  export XDG_CONFIG_HOME="$HOME/config" XDG_DATA_HOME="$HOME/data"
  export XDG_CACHE_HOME="$HOME/cache" XDG_STATE_HOME="$HOME/state"
  export NVIM_LOG_FILE="$HOME/nvim.log"
  nvim --headless -i NONE -n "$@"
)
test_editor --clean -l tests/test_mini_files_git.lua "$PWD"
NVIM_SCRIPT=tests/test_nvim.lua test_editor '+luafile packages/neovim/run.lua' +cquit
NVIM_SCRIPT=tests/test_nvim_restart.lua test_editor '+luafile packages/neovim/run.lua' +cquit
NVIM_SCRIPT=tests/test_nvim_lifecycle.lua test_editor '+luafile packages/neovim/run.lua' +cquit
```

The config check loads the generated Nushell configuration and tests trash defaults,
vi mode, SSH context and Git status. The Python tests check publishing with a
stub Typst compiler and local Git remotes, plus assignment generation and
Rex launching with a stub CLI. They never edit real
coursework or create live Rex sessions. Temporary fixtures go to Trash.

The mini.files test checks rendered status placement/colors, directory
aggregation, asynchronous/cache behavior, symlinks, and an actual rename.

The default config test checks filetype cleanup, LSP configuration merging, prompt
substitution, mappings, optional plugins, Typst commands and both bars.
The restart test repeats Typst FileType setup and cleanup before deferred plugins
run, without actually restarting the terminal. The lifecycle test covers spell
settings across splits, LSP attach and detach, prompt placement and tab labels.

See [Benchmarks](../bench/README.md) for manual performance measurements.
