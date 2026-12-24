{ pkgs, nvim, system }:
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
  check = name: tools: script:
    pkgs.runCommand name {
      nativeBuildInputs = [ trash pkgs.git ] ++ tools;
    } ''
      export HOME="$TMPDIR/home"
      mkdir -p "$HOME"
      cd ${../.}
      ${script}
      touch "$out"
    '';
in
{
  timewarrior = check "timewarrior-tests" [ pkgs.nodejs pkgs.lua5_1 pkgs.timewarrior ] ''
    export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
    run() { "$@"; }
    ${builtins.replaceStrings [ homeConfig.home.homeDirectory ] [ "$HOME" ] homeConfig.home.activation.timewarriorData.data}
    node --check config/hammerspoon/init.js
    TEST_TIMEW_HOME="$HOME" node --test tests/timewarrior.test.js
    TZ=:${pkgs.tzdata}/share/zoneinfo/America/Toronto lua tests/time_data.lua
  '';

  config = check "config-tests" [ pkgs.python3 pkgs.nushell pkgs.bash ] ''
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
    for marker in "" __NIX_DARWIN_SET_ENVIRONMENT_DONE=1 __HM_SESS_VARS_SOURCED=1; do
      login_env ${fileFor stock.config.home-manager.users.jbedm "env.nu"} $marker > "$TMPDIR/stock"
      login_env ${nuFile "env.nu"} $marker > "$TMPDIR/actual"
      grep -azq '^PATH=/test rex/bin:' "$TMPDIR/actual"
      cmp "$TMPDIR/stock" "$TMPDIR/actual"
    done
    nu --config ${nuFile "config.nu"} \
      --plugin-config ${nuFile "plugin.msgpackz"} \
      -c 'source tests/test_nushell.nu'
    python3 -B -m unittest discover -s tests -p 'test_*.py' -v
  '';
  neovim = check "neovim-tests" [ nvim ] ''
    export NVIM_LOG_FILE="$TMPDIR/nvim.log"
    for editor in ${nvim.unoptimized} ${nvim}; do
      HOME="$(mktemp -d)" OUTPUT="$TMPDIR/$(basename "$editor")" "$editor/bin/nvim" \
        --headless -n -i NONE '+luafile tests/test_nvim_queries.lua' +qa!
    done
    diff -u "$TMPDIR/$(basename ${nvim.unoptimized})" "$TMPDIR/$(basename ${nvim})"
    nvim --clean --headless -i NONE -n -l tests/test_mini_files_git.lua "$PWD"
    for test in tests/test_nvim.lua tests/test_nvim_restart.lua; do
      HOME="$(mktemp -d)" nvim --headless -i NONE -n "+luafile $test" +qa!
    done
  '';
}
