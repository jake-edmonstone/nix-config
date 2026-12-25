{
  config,
  lib,
  pkgs,
  ...
}:

let
  theme = import ../theme.nix;
  rgb = builtins.mapAttrs (_: theme.toNormalizedRGB lib) (removeAttrs theme.palette [ "name" ]);
in

{
  # nixpkgs tracks Sioyek's development branch rather than the old 2.0 tag.
  # The Homebrew cask still uses that deprecated release, so keep this Nix-managed.
  # https://github.com/Homebrew/homebrew-cask/blob/HEAD/Casks/s/sioyek.rb
  programs.sioyek = {
    enable = true;
    # TODO: remove once nixpkgs#566097 (or an equivalent fix) reaches our lock.
    # Sioyek reads shaders from Contents/Resources; without them PDFs are blank.
    package = pkgs.sioyek.overrideAttrs (old: {
      postInstall = old.postInstall + ''
        contents="$out/Applications/sioyek.app/Contents"
        mv "$contents/MacOS/"{shaders,prefs.config,keys.config,tutorial.pdf} "$contents/Resources/"
      '';
    });

    bindings = {
      # Sioyek uses D for the macOS Command modifier.
      copy = "<D-c>";
      # Vim-style history navigation (backspace is broken on macOS).
      prev_state = "<C-o>";
      next_state = "<C-i>";
    };

    # Selected theme (UI only — PDF content renders normally). All values are
    # strings per the home-manager option type; RGB floats are space-separated.
    config = {
      # Background (area around the PDF pages)
      background_color = rgb.background;
      dark_mode_background_color = theme.toNormalizedRGB lib theme.palettes.dark.background;

      # Custom document recoloring, when toggled in Sioyek.
      custom_background_color = rgb.background;
      custom_text_color = rgb.foreground;

      # UI
      ui_text_color = rgb.foreground;
      ui_background_color = rgb.background;
      ui_selected_text_color = rgb.foreground;
      ui_selected_background_color = rgb.selection;
      status_bar_color = rgb.background;
      status_bar_text_color = rgb.foreground;
      status_bar_font_size = "14";

      # Highlights
      text_highlight_color = rgb.yellow;
      visual_mark_color = "${rgb.background} 0.8";
      search_highlight_color = rgb.yellow;
      link_highlight_color = rgb.comment;
      synctex_highlight_color = rgb.green;

      highlight_color_a = rgb.orange;
      highlight_color_b = rgb.green;
      highlight_color_c = rgb.cyan;
      highlight_color_d = rgb.pink;
      highlight_color_e = rgb.purple;
      highlight_color_f = rgb.red;
      highlight_color_g = rgb.yellow;

      # Page separator
      page_separator_width = "2";
      page_separator_color = rgb.selection;

      # Titlebar
      macos_titlebar_color = rgb.background;

      # Font
      ui_font = "Maple Mono NF";
      font_size = "14";
    };
  };

  # Keep Sioyek's macOS data and preferences together in the XDG directory.
  # (Module is only imported from home/darwin.nix, so no platform guard needed.)
  home.file."Library/Application Support/sioyek".source =
    config.lib.file.mkOutOfStoreSymlink "${config.xdg.configHome}/sioyek";
}
