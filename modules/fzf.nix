_:

let
  inherit (import ../theme.nix) palette;
  fd = "fd --hidden --exclude .git --strip-cwd-prefix";
in

{
  programs.fzf = {
    enable = true;
    enableFishIntegration = true;
    defaultCommand = fd;
    fileWidget = {
      command = fd;
      options = [ "--preview 'bat -n --color=always --line-range :500 -- {}'" ];
    };
    changeDirWidget = {
      command = "${fd} --type=d";
      options = [ "--preview 'eza --tree --level=2 --color=always -- {} | head -200'" ];
    };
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
}
