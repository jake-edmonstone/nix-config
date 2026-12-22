{ config, ... }:

let
  inherit (import ../theme.nix) palette;
in

{
  programs.fzf = {
    enable = true;
    enableNushellIntegration = false;
    defaultCommand = "fd --hidden --exclude .git --strip-cwd-prefix";
    colors = {
      fg = palette.foreground;
      hl = palette.purple;
      "fg+" = palette.foreground;
      "bg+" = "-1";
      "hl+" = palette.purple;
      prompt = palette.green;
      pointer = palette.pink;
      marker = palette.pink;
      border = palette.comment;
    };
    defaultOptions = [ "--gutter=' '" ];
  };

  # Keep upstream Ctrl-R without wrapping Nu's Tab completer.
  programs.nushell.extraConfig = ''
    $env.FZF_CTRL_T_COMMAND = ""
    $env.FZF_ALT_C_COMMAND = ""
    source ${config.programs.fzf.package}/share/fzf/key-bindings.nu
  '';
}
