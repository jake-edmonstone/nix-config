_:

let
  inherit (import ../theme.nix) palette;
in

{
  programs.lazygit = {
    enable = true;
    enableNushellIntegration = false;

    settings = {
      update.method = "never";
      disableStartupPopups = true;
      promptToReturnFromSubprocess = false;
      gui = {
        separateStagedAndUnstagedFiles = false;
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
          selectedLineBgColor = [ palette.selection ];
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
            command = ''delta --paging=never --hyperlinks --hyperlinks-file-link-format="lazygit-edit://{path}:{line}"'';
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
