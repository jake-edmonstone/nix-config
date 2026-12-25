{
  lib,
  pkgs,
  config,
  ...
}:

{
  imports = [
    ./common.nix
    ../modules/nushell-login.nix
    ../modules/rex.nix
    ../modules/hammerspoon.nix
    # ../modules/anki.nix
    ../modules/sioyek.nix
  ];

  targets.darwin.currentHostDefaults.NSGlobalDomain."com.apple.mouse.tapBehavior" = 1;

  home = {
    sessionVariables = {
      HOMEBREW_PREFIX = "/opt/homebrew";
      HOMEBREW_CELLAR = "/opt/homebrew/Cellar";
      HOMEBREW_REPOSITORY = "/opt/homebrew/Library/.homebrew-is-managed-by-nix";
      NH_SHOW_ACTIVATION_LOGS = "1";
      # Restrict Typst to nix-darwin's managed fonts. Unrestricted macOS font
      # discovery selects different New Computer Modern faces and changes PDFs.
      TYPST_IGNORE_SYSTEM_FONTS = "true";
      TYPST_FONT_PATHS = "/Library/Fonts/Nix Fonts";
    };

    sessionPath = lib.mkBefore [
      "/opt/homebrew/bin"
      "/opt/homebrew/sbin"
    ];

    packages = [ pkgs.mas ];

    # A macOS login starts without XDG_CONFIG_HOME. Nested Nu shells use XDG.
    file."Library/Application Support/nushell".source =
      config.lib.file.mkOutOfStoreSymlink "${config.xdg.configHome}/nushell";
  };
}
