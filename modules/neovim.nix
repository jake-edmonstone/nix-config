{
  config,
  repoRoot,
  editors,
  ...
}:
{
  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
  };

  # zg updates both the word list and its compiled dictionary.
  xdg.dataFile."nvim/spell".source =
    config.lib.file.mkOutOfStoreSymlink "${repoRoot}/config/nvim/spell";

  home.packages = [ editors.neovim ];
}
