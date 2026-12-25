{
  config,
  editors,
  lib,
  pkgs,
  ...
}:

let
  nu = lib.getExe config.programs.nushell.package;
  publishPath = lib.makeBinPath [
    config.programs.git.package
    pkgs.typst
  ];
  assignmentPath = lib.makeBinPath [
    editors.neovim
    pkgs.coreutils
  ];
in
{
  home.packages = [
    (pkgs.runCommand "personal-scripts" { nativeBuildInputs = [ pkgs.makeWrapper ]; } ''
      # Rex and macOS trash come from the caller's PATH.
      install_script() {
        local name=$1 deps=$2
        makeWrapper ${nu} "$out/bin/$name" \
          --add-flags "--no-config-file ${../scripts}/$name" \
          --prefix PATH : "$deps"
        "$out/bin/$name" --help > /dev/null
      }

      install_script new-assignment ${assignmentPath}
      install_script resume-update ${publishPath}
      install_script website-notes-update ${publishPath}
    '')
  ];
}
