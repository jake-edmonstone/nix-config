_:

let
  theme = import ../theme.nix;
  inherit (theme) palette;
  selectedLine = if theme.isDark then palette.comment else palette.selection;
in

{
  programs.lazygit = {
    enable = true;
    enableNushellIntegration = false;

    settings = {
      disableStartupPopups = true;
      promptToReturnFromSubprocess = false;
      gui = {
        wrapLinesInDiffView = false;
        theme = {
          activeBorderColor = [
            palette.pink
            "bold"
          ];
          inactiveBorderColor = [ palette.purple ];
          searchingActiveBorderColor = [
            palette.cyan
            "bold"
          ];
          optionsTextColor = [ palette.comment ];
          selectedLineBgColor = [ selectedLine ];
          inactiveViewSelectedLineBgColor = [ "bold" ];
          cherryPickedCommitFgColor = [ palette.comment ];
          cherryPickedCommitBgColor = [ palette.cyan ];
          markedBaseCommitFgColor = [ palette.cyan ];
          markedBaseCommitBgColor = [ palette.yellow ];
          unstagedChangesColor = [ palette.red ];
          defaultFgColor = [ palette.foreground ];
        };
      };
      git = {
        diffRenderers = [
          {
            command = "delta --paging=never --line-numbers --hyperlinks --hyperlinks-file-link-format=\"lazygit-edit://{path}:{line}\"";
          }
        ];
      };
      os = {
        open = "start {{filename}}";
        openLink = "start {{link}}";
        editPreset = "nvim-remote";
      };
    };
  };
}
