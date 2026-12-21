{ pkgs, nvim }:
let
  fishInit = (import ../modules/fish.nix { inherit pkgs; }).programs.fish.interactiveShellInit;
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
  config = check "config-tests" [ pkgs.python3 pkgs.fish pkgs.jq pkgs.bash ] ''
    mkdir -p "$HOME/.config/fish"
    ln -s ${pkgs.fishPlugins.tide.src}/functions "$HOME/.config/fish/functions"
    # Seed the same universal settings used by the non-interactive prompt.
    sed -n '/^ *set -U tide_/p' ${pkgs.writeText "init.fish" fishInit} | fish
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
