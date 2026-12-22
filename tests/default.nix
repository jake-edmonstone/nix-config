{ pkgs, nvim, homeConfig }:
let
  nuFile = name: homeConfig.home.file."${homeConfig.programs.nushell.configDir}/${name}".source;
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
  config = check "config-tests" [ pkgs.python3 pkgs.nushell pkgs.jq pkgs.bash ] ''
    export XDG_CONFIG_HOME="$HOME/.config"
    mkdir -p "$XDG_CONFIG_HOME/nushell"
    nu --config ${nuFile "config.nu"} \
      --plugin-config ${nuFile "plugin.msgpackz"} \
      -c 'source tests/test_nushell.nu'
    python3 -B -m unittest discover -s tests -p 'test_*.py' -v
  '';
  neovim = check "neovim-tests" [ nvim ] ''
    export NVIM_LOG_FILE="$TMPDIR/nvim.log"
    nvim --clean --headless -i NONE -n -l tests/test_mini_files_git.lua "$PWD"
    for test in tests/test_nvim.lua tests/test_nvim_restart.lua; do
      HOME="$(mktemp -d)" nvim --headless -i NONE -n "+luafile $test" +qa!
    done
  '';
}
