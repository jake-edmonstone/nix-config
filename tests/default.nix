{
  pkgs,
  nvim,
  system,
}:
let
  homeConfig = system.config.home-manager.users.jbedm;
  stock = system.extendModules {
    modules = [ { home-manager.users.jbedm.disabledModules = [ ../modules/nushell-login.nix ]; } ];
  };
  fileFor = home: name: home.home.file."${home.programs.nushell.configDir}/${name}".source;
  nuFile = fileFor homeConfig;
  # Test fixtures stay inside the disposable build directory.
  trash = pkgs.writeShellScriptBin "trash" ''
    set -eu
    mv -- "$@" "$(mktemp -d "$TMPDIR/trash.XXXXXXXX")/"
  '';
  inherit (pkgs.lib) fileset;
  source =
    inputs:
    fileset.toSource {
      root = ../.;
      fileset = fileset.unions inputs;
    };
  testsMatching = pattern: fileset.fileFilter (file: builtins.match pattern file.name != null) ./.;
  check =
    name: inputs: tools: script:
    pkgs.runCommand name
      {
        nativeBuildInputs = [
          trash
          pkgs.git
        ]
        ++ tools;
      }
      ''
        export HOME="$TMPDIR/home"
        mkdir -p "$HOME"
        cd ${source inputs}
        ${script}
        touch "$out"
      '';
in
{
  formatting =
    check "config-formatting"
      [
        (fileset.fileFilter (file: file.hasExt "nix") ../.)
        (fileset.fileFilter (file: file.hasExt "lua" || file.name == "stylua.toml") ../config/nvim)
      ]
      [ pkgs.nixfmt pkgs.stylua ]
      ''
        find . -name '*.nix' -exec nixfmt --check {} +
        stylua --check config/nvim
      '';
  tracker =
    check "tracker-tests"
      [
        ../config/hammerspoon
        ../config/rex
        ./time_data.lua
        ./tracker.test.js
        ./tracker_test.py
        ../config/tracker
      ]
      [
        pkgs.nodejs
        pkgs.lua5_1
        pkgs.python3
        (import ../modules/tracker.nix { inherit pkgs; })
      ]
      ''
        export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
        run() { "$@"; }
        ${builtins.replaceStrings [ homeConfig.home.homeDirectory ] [ "$HOME" ]
          homeConfig.home.activation.trackerData.data
        }
        test -d "$XDG_DATA_HOME/tracker"
        test "$(stat -c %a "$XDG_DATA_HOME/tracker")" = 700
        node --check config/hammerspoon/init.js
        python3 -B tests/tracker_test.py
        node --test tests/tracker.test.js
        TZ=:${pkgs.tzdata}/share/zoneinfo/America/Toronto lua tests/time_data.lua
      '';

  config =
    check "config-tests"
      [
        ../scripts
        ./test_nushell.nu
        (testsMatching "test_.*[.]py")
      ]
      [ pkgs.python3 pkgs.nushell pkgs.bash ]
      ''
        export XDG_CONFIG_HOME="$HOME/.config"
        mkdir -p "$XDG_CONFIG_HOME/nushell"
        # Use the configured identity to exercise the fast path, but keep Nu's
        # files in the disposable directory and compare exports without ordering.
        login_env() {
          env -i HOME=${homeConfig.home.homeDirectory} USER=${homeConfig.home.username} \
            TERM=xterm-256color PATH=/custom:/usr/bin:/bin REX_BIN_DIR="/test rex/bin" \
            "''${@:2}" ${pkgs.nushell}/bin/nu --no-history --config-home "$XDG_CONFIG_HOME/nushell" \
            --env-config "$1" -c '^${pkgs.coreutils}/bin/env -0' | sort -z
        }
        compare_login() {
          login_env ${fileFor stock.config.home-manager.users.jbedm "env.nu"} "$@" > "$TMPDIR/stock"
          login_env ${nuFile "env.nu"} "$@" > "$TMPDIR/actual"
          grep -azq '^PATH=/test rex/bin:' "$TMPDIR/actual"
          cmp "$TMPDIR/stock" "$TMPDIR/actual"
        }
        compare_login
        compare_login __NIX_DARWIN_SET_ENVIRONMENT_DONE=1
        compare_login __HM_SESS_VARS_SOURCED=1
        compare_login __NIXOS_SET_ENVIRONMENT_DONE=1
        compare_login __NIX_DARWIN_SET_ENVIRONMENT_DONE=1 __HM_SESS_VARS_SOURCED=1
        compare_login USER=another-user
        compare_login HOME="$HOME"
        compare_login PATH="/unusual path:/usr/bin:/bin"
        nu --config ${nuFile "config.nu"} \
          --plugin-config ${nuFile "plugin.msgpackz"} \
          -c 'source tests/test_nushell.nu'
        python3 -B -m unittest discover -s tests -p 'test_*.py' -v
      '';
  sioyek = pkgs.runCommand "sioyek-resources" { } ''
    cd "${homeConfig.programs.sioyek.package}/Applications/sioyek.app/Contents/Resources"
    for file in shaders/simple.vertex shaders/simple.fragment prefs.config keys.config tutorial.pdf; do
      test -s "$file" || { echo "Missing Sioyek resource: $file" >&2; exit 1; }
    done
    touch "$out"
  '';
  neovim =
    check "neovim-tests"
      [
        ../config/nvim/lua
        (testsMatching "test_.*[.]lua")
      ]
      [ nvim ]
      ''
        export NVIM_LOG_FILE="$TMPDIR/nvim.log"
        fresh_home() {
          HOME="$(mktemp -d)"
          export XDG_CONFIG_HOME="$HOME/.config" XDG_CACHE_HOME="$HOME/.cache"
          export XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
        }
        run_lua() {
          fresh_home
          NVIM_SCRIPT="$2" "$1/bin/nvim" --headless -n -i NONE '+luafile ${../packages/neovim/run.lua}' +cquit
        }
        for editor in ${nvim.unoptimized} ${nvim}; do
          OUTPUT="$TMPDIR/$(basename "$editor")" run_lua "$editor" tests/test_nvim_queries.lua
        done
        diff -u "$TMPDIR/$(basename ${nvim.unoptimized})" "$TMPDIR/$(basename ${nvim})"
        fresh_home
        nvim --clean --headless -i NONE -n -l tests/test_mini_files_git.lua "$PWD"
        for test in tests/test_nvim.lua tests/test_nvim_restart.lua tests/test_nvim_lifecycle.lua; do
          run_lua ${nvim} "$test"
        done
        fresh_home
        PATH=/usr/bin:/bin NVIM_SCRIPT=tests/test_tools.lua ${nvim}/bin/nvim --headless -n -i NONE '+luafile ${../packages/neovim/run.lua}' +cquit
      '';
}
