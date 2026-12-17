{
  config,
  editors,
  pkgs,
  ...
}:
{
  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
  };

  # zg updates both the word list and its compiled dictionary.
  xdg.dataFile."nvim/spell".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/config/nvim/spell";

  xdg.configFile."nvim-old".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/config/nvim-old";
  home.packages = [
    editors.neovim
    (pkgs.writeShellScriptBin "nvim-old" ''
      export NVIM_APPNAME=nvim-old
      exec ${editors.oldNeovim}/bin/nvim "$@"
    '')
  ];
}
