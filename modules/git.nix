{ config, lib, ... }:

let
  theme = import ../theme.nix;
in

{
  programs = {
    git = {
      enable = true;

      # Global gitignore. Content lives in config/git/ignore so non-nix readers
      # can inspect it; the readFile pulls it into the nix-managed list.
      ignores = lib.splitString "\n" (
        lib.strings.removeSuffix "\n" (builtins.readFile ../config/git/ignore)
      );

      settings = {
        # Host modules can override the default personal identity.
        user = {
          name = lib.mkDefault "jake-edmonstone";
          email = lib.mkDefault "jbedmonstone@gmail.com";
        };
        # core.editor is unset: modules/neovim.nix already sets
        # EDITOR=nvim, and git falls back to $EDITOR when core.editor is unset.
        # Let repeated git status calls skip directories whose contents haven't changed.
        core.untrackedCache = true;
        pull.rebase = true;
        merge.conflictstyle = "zdiff3";
        rebase = {
          autostash = true;
          updateRefs = true;
        };
        diff = {
          algorithm = "histogram";
          colorMoved = "no";
          renames = true;
        };
        rerere.enabled = true;
        init.defaultBranch = "master";
        branch.sort = "-committerdate";
        column.ui = "auto";
        fetch = {
          prune = true;
          writeCommitGraph = true;
        };
        push = {
          autoSetupRemote = true;
          followTags = true;
        };
        help.autocorrect = "prompt";
      };
    };

    delta = {
      enable = true;
      enableGitIntegration = true;
      options = {
        line-numbers = true;
        navigate = true;
        syntax-theme = theme.palette.name;
      }
      // lib.optionalAttrs theme.isDark { dark = true; }
      // lib.optionalAttrs theme.isLight { light = true; };
    };

    gh.enable = true;
  };

  home.file.".agents/skills/gh".source = "${config.programs.gh.package.src}/skills/gh";
}
