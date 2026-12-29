# Configuration checks

Run `nix flake check` from the repository root on Apple Silicon. This tests
the configuration in isolated builds without switching your system.

To run one check, replace `neovim` with any name below:

```sh
nix build -L --no-link .#checks.aarch64-darwin.neovim
```

- `neovim`: packaged editor, plugins, lifecycle, tools on a minimal PATH and
  Tree-sitter query results compared with the stock build.
- `config`: Nushell behavior, publishing and assignment scripts with local fixtures.
- `timewarrior`: menu and dashboard behavior.
- `sioyek`: bundled shaders, configuration and tutorial.
- `formatting`: Nix and Neovim formatting.

See [check definitions](default.nix) for individual test commands.
[Benchmarks](../bench/README.md) run separately.
