{ config, ... }:

{
  # Keep live config edits independent of a rebuild.
  xdg.configFile."Hammerspoon2/init.js".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/config/hammerspoon/init.js";
}
