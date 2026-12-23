{ lib, pkgs, ... }:
let
  theme = import ../theme.nix;
  inherit (theme) palette;
  rgb = hex: "38;2;" + theme.toRGB lib hex;
  extensions = color: lib.concatMapStringsSep ":" (ext: "*.${ext}=${rgb color}");
  # Adapt eza-community/eza-themes' Dracula file types to LS_COLORS suffixes.
  lsColors = with palette; lib.concatStringsSep ":" [
    "fi=${rgb foreground}"
    "di=1;${rgb cyan}"
    "ex=${rgb green}"
    "ln=${rgb purple}"
    "or=${rgb red}"
    "pi=${rgb comment}"
    "bd=${rgb red}"
    "cd=${rgb red}"
    (extensions cyan [
      "c" "cc" "cpp" "cxx" "h" "hh" "hpp" "rs" "go" "py" "lua" "nix" "nu"
      "sh" "js" "ts" "java" "swift" "lean" "hs" "o" "a" "so" "dylib" "class"
    ])
    (extensions pink [ "zip" "tar" "gz" "bz2" "xz" "zst" "7z" "rar" ])
    (extensions orange [ "jpg" "jpeg" "png" "gif" "svg" "webp" "heic" "tiff" "avif" ])
    (extensions red [ "mp4" "mov" "mkv" "avi" "webm" "tmp" "swp" "bak" ])
    (extensions green [ "mp3" "wav" "flac" "ogg" "m4a" "aac" ])
    (extensions comment [ "mk" "cmake" "lock" ])
    "*Makefile=${rgb comment}"
    "*CMakeLists.txt=${rgb comment}"
  ];
in
{
  programs.nushell = {
    enable = true;
    plugins = [ pkgs.nushellPlugins.gstat ];
    completions = [ "nix" "typst" ];
    shellAliases = {
      lg = "lazygit";
      ll = "ls -l";
      la = "ls -a";
      lla = "ls -la";
      lt = "tree";
      grep = "grep --ignore-case --color=auto";
    };
    settings = {
      rm.always_trash = true;
      show_banner = false;
      edit_mode = "vi";
      history.file_format = "sqlite";
      buffer_editor = "nvim";
      highlight_resolved_externals = true;
      cursor_shape = {
        vi_insert = "blink_line";
        vi_normal = "blink_block";
      };
      completions.use_ls_colors = false;
    };

    extraConfig = ''
      def l [] {
        ls | sort-by -i { |f| $f.type != "dir" } name | grid -ic
      }

      # Inline completion avoids the background worker's redraw delay.
      @interactive
      def complete-external [place: record] {
        let spans = $place.command
        let results = try {
          if $spans.0 == "nh" {
            COMPLETE=nu ^nh -- ...($spans | skip 1) | from json
          } else {
            ^${lib.getExe pkgs.carapace} $spans.0 nushell ...$spans | from json
          }
        } catch { null }
        if ($results | is-empty) { {completions: [], fallback: true} } else { $results }
      }
      $env.config.completions.external.completer = {|place| complete-external $place }

      def --env mkcd [dir: path] { mkdir $dir; cd $dir }

      if $nu.is-interactive {
        let soft = (ulimit -Sn | get 0.soft)
        if $soft != "unlimited" and $soft < 8192 {
          let hard = (ulimit -Hn | get 0.hard)
          ulimit -Sn (if $hard == "unlimited" { 8192 } else { [$hard 8192] | math min })
        }
      }

      const theme = ${builtins.toJSON palette}
      $env.LS_COLORS = "${lsColors}"
    '' + builtins.readFile ../config/nushell/theme.nu + builtins.readFile ../config/nushell/prompt.nu;
  };
}
