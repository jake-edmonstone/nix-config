{
  config,
  lib,
  pkgs,
  ...
}:

let
  theme = import ../theme.nix;
in

{
  imports = [
    ../modules/git.nix
    ../modules/nushell.nix
    ../modules/fzf.nix
    ../modules/lazygit.nix
    ../modules/neovim.nix
    ../modules/codex.nix
    ../modules/python.nix
    # ../modules/jupyter.nix
    ../modules/nh.nix
    ../modules/copilot.nix
    ../modules/scripts.nix
  ];

  _module.args.repoRoot = "${config.home.homeDirectory}/nix-config";

  home = {
    # Compatibility pin for data/layout migrations, not the package release.
    stateVersion = "26.11";

    sessionVariables.TYPST_ROOT = "${config.home.homeDirectory}/work";

    packages = with pkgs; [
      typst
      elan
      nodejs
      # ghc
      cmake
      docker-client
      mosh
      tree
      wget
      ffmpeg
      imagemagick
      ghostscript
      poppler-utils # provides pdftotext
      timewarrior
    ];

    file.".clang-format".source = ../config/clang/clang-format;

    # Both Rex and Hammerspoon run timew without a terminal for first-run prompts.
    activation.timewarriorData = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p "${config.xdg.configHome}/timewarrior" "${config.xdg.dataHome}/timewarrior/data"
    '';

    # ~/.hushlogin must be a real empty file rather than a store symlink so
    # login services can read it directly.
    activation.writeHushlogin = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [[ ! -e "$HOME/.hushlogin" && ! -L "$HOME/.hushlogin" ]]; then
        run touch "$HOME/.hushlogin"
      fi
    '';
  };

  # Configuration reference manuals are expensive to generate and available
  # online; ordinary package man pages remain enabled.
  manual.manpages.enable = false;

  programs = {
    man.generateCaches = false;

    bat = {
      enable = true;
      config.theme = theme.palette.name;
    };

    fd.enable = true;
    zoxide.enable = true;

    pandoc.enable = true;

    ripgrep.enable = true;
  };

  # Use standard XDG paths for tools such as lazygit. On Darwin, this also
  # avoids their fallback to ~/Library/Application Support.
  xdg.enable = true;

}
