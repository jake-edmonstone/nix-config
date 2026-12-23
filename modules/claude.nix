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
  # Claude's LSP plugins need these on its PATH, independently of Neovim's
  # wrapper-local dependencies. Nix shares the same package store paths.
  home.packages = with pkgs; [
    jq # statusline.sh
    lua-language-server
    pyright
  ];

  programs.claude-code = {
    enable = true;
    context = lib.mkDefault ../config/claude/CLAUDE.md;
    settings = lib.mkDefault (import ../config/claude/settings.nix { inherit config; });
  };

  home.file.".claude/statusline.sh" = {
    source = pkgs.replaceVars ../config/claude/statusline.sh {
      dirRgb = theme.toRGB lib theme.palette.purple;
      gitRgb = theme.toRGB lib theme.palette.pink;
    };
    executable = true;
  };
}
