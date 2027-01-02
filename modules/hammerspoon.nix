{
  repoRoot,
  config,
  lib,
  osConfig,
  ...
}:

{
  targets.darwin.defaults."net.tenshu.Hammerspoon-2".dockMenuBehaviour = "menuBar";

  # Keep live config edits independent of a rebuild.
  xdg.configFile =
    lib.genAttrs
      [
        "Hammerspoon2/init.js"
        "Hammerspoon2/dashboard.js"
        "Hammerspoon2/hyper-log.js"
        "Hammerspoon2/tracker.js"
      ]
      (name: {
        source = config.lib.file.mkOutOfStoreSymlink "${repoRoot}/config/hammerspoon/${baseNameOf name}";
      })
    // {
      "Hammerspoon2/rex".source =
        config.lib.file.mkOutOfStoreSymlink "${osConfig.homebrew.prefix}/bin/rex";
      "Hammerspoon2/tracker-dir.js".text =
        "module.exports = ${builtins.toJSON "${config.xdg.dataHome}/tracker"};";
    };
}
