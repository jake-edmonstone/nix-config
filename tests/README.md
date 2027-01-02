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
- `tracker`: SQLite storage, menu and dashboard behavior. Run `python3 -B tests/bench_tracker.py --size 10000` with the installed tracker for isolated median and nearest-rank p95 timings. The fixture is reset between samples and trashed on exit.
- `sioyek`: bundled shaders, configuration and tutorial.
- `formatting`: Nix and Neovim formatting.

See [check definitions](default.nix) for individual test commands.
[Benchmarks](../bench/README.md) run separately.
