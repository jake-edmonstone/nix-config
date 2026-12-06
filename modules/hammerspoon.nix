{ config, ... }:

{
  targets.darwin.defaults."net.tenshu.Hammerspoon-2".dockMenuBehaviour = "menuBar";

  # Keep live config edits independent of a rebuild.
  xdg.configFile."Hammerspoon2/init.js".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/config/hammerspoon/init.js";
}
