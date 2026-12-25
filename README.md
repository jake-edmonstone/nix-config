# Jake’s Mac configuration

This flake configures `Jakes-MacBook`, an Apple silicon Mac running nix-darwin
and Home Manager. It expects the account `jbedm` (UID 501, GID 20) and a checkout
at `/Users/jbedm/nix-config`.

## Install and update

For first setup, sign in to the Mac App Store and run `./install.sh` from the
checkout. It installs or migrates to Determinate Nix, links `/etc/nix-darwin`
and switches to the system defined here. If prompted to install Xcode Command
Line Tools, finish the installation and rerun the script.

For subsequent changes, run these commands from the repository root.

```sh
nix flake check
nix build --no-link .#darwinConfigurations.Jakes-MacBook.system
nh darwin switch
```

The first two commands test and build without activating the system. The last
one applies the changes. Follow the [Rex instructions](config/rex/README.md)
after changing terminal settings.

Git-backed flakes include edits to tracked files. Stage new files when ready
so Nix can see them. In a POSIX shell, `nix build path:"$PWD"#nvim` also
includes untracked files, but copies the whole checkout into the Nix store,
including `.git` and ignored files. Check for private files before using it.

## Where things live

- [flake.nix](flake.nix) connects the host, packages and checks.
  [hosts/darwin](hosts/darwin) owns macOS defaults, fonts and Homebrew.
- [home](home) selects the active [Home Manager modules](modules).
  [theme.nix](theme.nix) selects the shared palette.
- [packages](packages) contains the editor build, Nushell overlay and Typst
  documentation server. [scripts](scripts) contains the assignment and publishing tools.
- [config/nvim](config/nvim) is embedded in the editor. Build `nix build .#nvim`
  and run `./result/bin/nvim` to try changes before switching. The
  `#nvim-unoptimized` package uses the same config with stock Tree-sitter.
- The [spell dictionary](config/nvim/spell) and [Hammerspoon scripts](config/hammerspoon)
  use live symlinks into this checkout. Adding spelling words changes files
  here. Reload Hammerspoon after editing its scripts.

See [checks](tests/README.md), [benchmarks](bench/README.md) and
[temporary workarounds](TECH_DEBT.md) for verification and upgrade guidance.
