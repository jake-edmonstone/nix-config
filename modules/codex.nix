{
  config,
  lib,
  pkgs,
  ...
}:

let
  home = config.home.homeDirectory;
  theme = import ../theme.nix;
  typstDocs = pkgs.buildNpmPackage {
    pname = "typst-docs-mcp";
    version = "0.1.0";
    src = pkgs.fetchgit {
      url = "https://forge.dikka.dev/lab/typst-agent-toolkit.git";
      rev = "0e218cfc80486c51ebb6fce53ef59f69440e4679";
      hash = "sha256-ml74QZiVHmLknYaXHWlVXNSMYXbcRPTD9dQYmyXvVD8=";
    };
    npmDepsHash = "sha256-2xQxlbuw2fY9fwvTka5lPEsqLrXfT2C1RUOcd03eKrg=";
    meta.mainProgram = "typst-docs-mcp";
  };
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
      model = "gpt-6.2-sol";
      model_reasoning_effort = "medium";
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

      projects = {
        "${home}/nix-config".trust_level = "trusted";
        "${home}/work".trust_level = "trusted";
        "${home}/work/academic/undergrad/4A/cs350".trust_level = "trusted";
        "${home}/work/research/drp-presentation".trust_level = "trusted";
        "${home}/projects/jake-edmonstone.github.io".trust_level = "trusted";
        "${home}/projects/poker-study".trust_level = "trusted";
        "${home}/projects".trust_level = "trusted";
        "${home}/misc".trust_level = "trusted";
        "${home}".trust_level = "trusted";
      }
      // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
        "${home}/Library/Mobile Documents/com~apple~CloudDocs".trust_level = "trusted";
      };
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
