let
  mode = "dark"; # "light" or "dark"

  channels =
    lib: hex:
    map (i: lib.trivial.fromHexString (builtins.substring i 2 hex)) [
      1
      3
      5
    ];

  # Round to five decimal places without relying on Nix's float formatting.
  normalized =
    lib: value:
    if value == 255 then
      "1.00000"
    else
      "0." + lib.fixedWidthNumber 5 (builtins.div (value * 100000 + 127) 255);

  palettes = {
    dark = {
      name = "Dracula";
      diffAdd = "#002800";
      diffDelete = "#3F0001";
      diffAddEmphasis = "#006000";
      diffDeleteEmphasis = "#901011";
      background = "#282A36";
      currentLine = "#44475A";
      currentLineSolid = "#353747";
      cursorLine = "#2E303E";
      statuslineForeground = "#ABB2BF";
      statuslineModeForeground = "#191A21";
      selection = "#44475A";
      foreground = "#F8F8F2";
      comment = "#6272A4";
      red = "#FF5555";
      orange = "#FFB86C";
      yellow = "#F1FA8C";
      green = "#50FA7B";
      cyan = "#8BE9FD";
      purple = "#BD93F9";
      pink = "#FF79C6";
    };

    light = {
      name = "Catppuccin Latte";
      background = "#EFF1F5";
      currentLine = "#9CA0B0";
      currentLineSolid = "#E6E9EF";
      selection = "#CCD0DA";
      foreground = "#4C4F69";
      comment = "#7C7F93";
      red = "#D20F39";
      orange = "#FE640B";
      yellow = "#DF8E1D";
      green = "#40A02B";
      cyan = "#179299";
      purple = "#8839EF";
      pink = "#EA76CB";
    };
  };

  palette =
    if builtins.hasAttr mode palettes then
      builtins.getAttr mode palettes
    else
      throw "theme.nix: mode must be either \"dark\" or \"light\"";
in
{
  inherit mode palette palettes;
  isDark = mode == "dark";
  isLight = mode == "light";
  toRGB = lib: hex: lib.concatMapStringsSep ";" toString (channels lib hex);
  toNormalizedRGB = lib: hex: lib.concatMapStringsSep " " (normalized lib) (channels lib hex);
}
