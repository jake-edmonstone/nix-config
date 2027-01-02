{
  pkgs,
  lib,
  config,
  ...
}:

let
  theme = import ../theme.nix;
  themeFile = palette: ''
    background = ${palette.background}
    foreground = ${palette.foreground}
    cursor-color = ${palette.foreground}
    cursor-text = ${palette.background}
    selection-background = ${palette.selection}
    selection-foreground = ${palette.foreground}
    palette = 0=${palette.background}
    palette = 1=${palette.red}
    palette = 2=${palette.green}
    palette = 3=${palette.yellow}
    palette = 4=${palette.purple}
    palette = 5=${palette.pink}
    palette = 6=${palette.cyan}
    palette = 7=${palette.foreground}
    palette = 8=${palette.comment}
    palette = 9=${palette.red}
    palette = 10=${palette.green}
    palette = 11=${palette.yellow}
    palette = 12=${palette.purple}
    palette = 13=${palette.pink}
    palette = 14=${palette.cyan}
    palette = 15=${palette.foreground}
  '';
in
{
  xdg.configFile =
    lib.genAttrs
      [
        "rex/init.lua"
        "rex/dashboard.lua"
        "rex/quick_terminal.lua"
        "rex/tracker.lua"
        "rex/time_data.lua"
      ]
      (name: {
        source = ../config + "/${name}";
      })
    // {
      "rex/time_config.lua".text = ''
        return {
          tracker = "${
            lib.getExe' (import ./tracker.nix {
              inherit pkgs;
              inherit (config.xdg) dataHome;
            }) "tracker"
          }",
          purple = "${theme.palette.purple}",
          green = "${theme.palette.green}",
          comment = "${theme.palette.comment}",
          red = "${theme.palette.red}",
        }
      '';
      "rex/themes/Dracula".text = themeFile theme.palettes.dark;
      "rex/themes/Catppuccin Latte".text = themeFile theme.palettes.light;
    };

  programs.nushell.extraEnv = ''
    if ($env.REX_BIN_DIR? | is-not-empty) {
      $env.PATH = ($env.PATH | prepend $env.REX_BIN_DIR | uniq)
    }
  '';

  targets.darwin.defaults."com.superlogical.rex" = {
    # Captured from Rex's saved UI preferences; do not include runtime state.
    "rex.agents.names-sessions" = false;
    "Workspace.interfaceStyle" = "blendTheme";
    "Workspace.experiments.isAdvancedAppearanceEnabled" = true;
    "Workspace.usesAdvancedCustomization" = true;
    "Workspace.windowTransparencyPercent" = 35;
    "Workspace.windowBlurPercent" = 20;
    "Workspace.usesPaneGlass" = false;
    "Workspace.paneDensity" = "compact";
    "Workspace.inactivePaneFadeMode" = "both";
    "Workspace.usesStandardInactiveWindowPaneStyles" = true;
    "Workspace.paneHeaderVisibility" = "onHover";
    "Workspace.tabStyle" = "horizontal";
    "Workspace.tabBarEdge" = "top";
    "Workspace.toolbarBehavior" = "alwaysShow";
    "Workspace.sidebarShowsNavigation" = true;
    "Workspace.hiddenChromeButtons" = [
      "activity"
      "commandPalette"
    ];
    "Workspace.shellIconTheme" = "themed";
    "Workspace.tabIconCount" = 3;
    "Workspace.tabIconTintMode" = "off";
    "Workspace.tabsFillAvailableSpace" = true;
    "Workspace.showsProcessesInActivity" = true;
    "Workspace.experiments.usesNewQuickSwitcher" = false;
    "Workspace.experiments.terminalGridAnchor" = "top";
    "Workspace.terminalFontName" = "Maple Mono NF";
    "Workspace.terminalFontPointSize" = 18.0;
    "Workspace.terminalCellHeightPercent" = 10.0;
    "Workspace.terminalPaddingY" = 4.0;
    "Workspace.terminalCursorStyleForced" = false;
    "Workspace.terminalCopyOnSelect" = true;
    "Workspace.terminalSelectionRoundedCorners" = true;
    "Workspace.terminalSmoothScrolling" = true;
    "Workspace.terminalPaddingColor" = "extend";
    "Workspace.cursorShadersEnabled" = true;
    "Workspace.cursorShader" = "warp";
  };
}
