{
  config,
  repoRoot,
  lib,
  pkgs,
  ...
}:

let
  home = config.home.homeDirectory;
  theme = import ../theme.nix;
  typstDocs = pkgs.callPackage ../packages/typst-docs-mcp.nix { };
  trustedProjects = [
    home
    repoRoot
    "${home}/work"
    "${home}/work/academic/undergrad/4A/cs350"
    "${home}/work/research/drp-presentation"
    "${home}/projects/jake-edmonstone.github.io"
    "${home}/projects/poker-study"
    "${home}/projects"
    "${home}/misc"
  ]
  ++ lib.optional pkgs.stdenv.hostPlatform.isDarwin "${home}/Library/Mobile Documents/com~apple~CloudDocs";
  chromeTheme = palette: {
    accent = palette.pink;
    contrast = 60;
    fonts = {
      code = "Maple Mono NF";
      ui = "SF Pro Text";
    };
    ink = palette.foreground;
    opaqueWindows = false;
    semanticColors = {
      diffAdded = palette.green;
      diffRemoved = palette.red;
      skill = palette.pink;
    };
    surface = palette.background;
  };
in

{
  programs.mcp = {
    enable = true;
    servers.nixos = {
      command = "${pkgs.mcp-nixos}/bin/mcp-nixos";
    };
    servers.superlogical = {
      url = "https://www.superlogical.com/rex/community-mcp";
    };
    servers.typst = {
      command = lib.getExe typstDocs;
      env.CODEX_MCP_PROTOCOL_VERSION = "2026-07-28";
    };
  };

  programs.codex = {
    enable = true;
    package = pkgs.codex;
    enableMcpIntegration = true;
    # Preserve Codex-written state such as hook trust; declared settings still win.
    mutableSettings = true;

    context = ''
      Use `trash` for filesystem deletions so files remain recoverable. Never use `rm` or `unlink`.
      When launching Neovim from Codex, set `NVIM_LOG_FILE` to a writable file under `/tmp` in the command (for example, `NVIM_LOG_FILE=/tmp/nvim-codex.log nvim`). Do this even for `--clean` and `--headless` runs so Neovim does not create `nvim.log` in the working directory.
    '';

    rules.delete-safely = ''
      prefix_rule(
          pattern = [["rm", "/bin/rm", "/usr/bin/rm", "unlink", "/bin/unlink", "/usr/bin/unlink"]],
          decision = "forbidden",
          justification = "Use `trash` instead so deleted files remain recoverable.",
          match = ["rm file", "/bin/rm -rf build", "unlink symlink"],
          not_match = ["trash file"],
      )
    '';

    settings = {
      model = "gpt-6.3-astra";
      model_reasoning_effort = "low";
      sandbox_mode = "workspace-write";
      approval_policy = "on-request";
      approvals_reviewer = "user";

      # Typst's stdio server requires the newer protocol.
      features.mcp_2026_07_28 = true;

      tui = {
        alternate_screen = "always";
        vim_mode_default = true;
        theme = if theme.isDark then "dracula" else "catppuccin-latte";
      };

      notice = {
        hide_gpt5_1_migration_prompt = true;
        "hide_gpt-5.1-codex-max_migration_prompt" = true;
        model_migrations."gpt-5.3-codex" = "gpt-5.4";
      };

      plugins."github@openai-curated".enabled = true;

      projects = lib.genAttrs trustedProjects (_: {
        trust_level = "trusted";
      });
    }
    // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
      desktop = {
        appearanceTheme = theme.mode;
        appearanceLightCodeThemeId = "catppuccin";
        appearanceDarkCodeThemeId = "dracula";
        appearanceLightChromeTheme = chromeTheme theme.palettes.light;
        appearanceDarkChromeTheme = chromeTheme theme.palettes.dark;
      };
    };
  };
}
