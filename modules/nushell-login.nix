{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}:
let
  inherit (config.home) username homeDirectory sessionVariablesPackage;
  # Evaluate only the managed login scripts, never the builder's environment.
  vars = pkgs.runCommandLocal "nu-login.json" { } ''
    env -i HOME=${lib.escapeShellArg homeDirectory} USER=${lib.escapeShellArg username} \
      ${pkgs.bash}/bin/bash -ec '
        source ${osConfig.system.build.setEnvironment}
        source ${sessionVariablesPackage}/etc/profile.d/hm-session-vars.sh
        exec ${pkgs.jq}/bin/jq -n "env | del(.HOME,.USER,.TERM,.PWD,.SHLVL,._,.OLDPWD) | .PATH |= split(\":\")"
      ' > "$out"
  '';
in
{
  # TODO: retire when Home Manager has native login generation (TECH_DEBT.md).
  # The generated markers let the stock loader skip its subprocess. Leave
  # partially initialized environments to that loader, including inherited PATH.
  home.file."${config.programs.nushell.configDir}/env.nu".text = lib.mkBefore ''
    if ($env.HOME == ${builtins.toJSON homeDirectory} and $env.USER? == ${builtins.toJSON username}
        and ($env.__HM_SESS_VARS_SOURCED? | is-empty)
        and ($env.__NIX_DARWIN_SET_ENVIRONMENT_DONE? | is-empty)
        and ($env.__NIXOS_SET_ENVIRONMENT_DONE? | is-empty)) {
      load-env (open --raw ${vars} | from json)
    }
  '';
}
