plugin use gstat
def git-info [] {
  # Reuse one status snapshot instead of spawning Git for each prompt segment.
  let g = (gstat .)
  if $g.state == "no_state" {return ""}
  let staged = ($g.idx_added_staged + $g.idx_modified_staged + $g.idx_deleted_staged + $g.idx_renamed + $g.idx_type_changed)
  let dirty = ($g.wt_modified + $g.wt_deleted + $g.wt_type_changed + $g.wt_renamed)
  mut label = $" (ansi $theme.foreground)on (ansi $theme.pink)($g.branch)"
  for x in [[icon count color];
    ["⇣" $g.behind $theme.green]
    ["⇡" $g.ahead $theme.green]
    ["*" $g.stashes $theme.green]
    ["~" $g.conflicts $theme.red]
    ["+" $staged $theme.orange]
    ["!" $dirty $theme.orange]
    ["?" $g.wt_untracked $theme.green]
  ] {
    if $x.count > 0 { $label += $" (ansi $x.color)($x.icon)($x.count)" }
  }
  $label + (ansi reset)
}
def prompt-path [] {
  let markers = [.bzr .citc .git .hg .node-version .python-version .ruby-version .shorten_folder_marker .svn .terraform bun.lockb Cargo.toml composer.json CVS go.mod package.json build.zig]
  let purple = (ansi $theme.purple)
  let reset = (ansi reset)
  let bold = (ansi attr_bold)
  mut prefix = ""
  if $env.PWD == $nu.home-dir and ("SSH_TTY" in $env or "SSH_CONNECTION" in $env) {
    let host = (sys host | get hostname | split row . | first)
    $prefix = $"(ansi $theme.cyan)($env.USER)($reset) in ($purple)($host)($reset) in "
  }
  let home = ($env.PWD == $nu.home-dir or ($env.PWD | str starts-with $"($nu.home-dir)/"))
  let path = if $home { $env.PWD | str replace $nu.home-dir "~" } else { $env.PWD }
  mut parts = ($path | split row "/")
  mut parent = if $home { $nu.home-dir } else { "/" }
  for item in ($parts | drop | enumerate | skip 1) {
    let dir = $item.item
    $parent = ($parent | path join $dir)
    let base = $parent
    let candidates = $markers | each {|m| $base | path join $m }
    if ($candidates | path exists | any {|exists| $exists }) {
      $parts = ($parts | update $item.index $"($bold)($dir)($reset)($purple)")
    }
  }
  let tail = ($parts | last)
  let head = ($parts | drop | str join "/")
  let slash = if ($parts | length) > 1 { "/" } else { "" }
  $"($prefix)($purple)($head)($slash)($bold)($tail)($reset)"
}

def duration-label [ms: int] {
  let h = $ms // 3600000
  let m = $ms // 60000 mod 60
  let s = $ms // 1000 mod 60
  if $h > 0 { $"($h)h ($m)m ($s)s" } else if $m > 0 { $"($m)m ($s)s" } else { $"($s)s" }
}

$env.PROMPT_COMMAND = {||
  let err = $env.LAST_EXIT_CODE
  let ms = ($env.CMD_DURATION_MS? | default 0 | into int)
  let left = (char nl) + (prompt-path)
  mut right = ""
  let jobs = (job list | length)
  if $jobs > 0 { $right += $" (ansi $theme.green) ($jobs)" }
  if "VIRTUAL_ENV" in $env { $right += $" (ansi $theme.cyan)($env.VIRTUAL_ENV | path basename)" }
  if ("IN_NIX_SHELL" in $env) or ($env.PATH | any {|p| $p starts-with "/nix/store/" }) { $right += $" (ansi $theme.cyan) ($env.IN_NIX_SHELL? | default 'shell')" }
  if $ms > 3000 { $right += $" (ansi $theme.yellow)(duration-label $ms)" }
  if $err != 0 { $right += $" (ansi $theme.red)✘ ($err)" }
  let suffix = $right + (ansi reset) + (char nl)
  # Render immediately; update this prompt when repository status arrives.
  job spawn --auto-kill {
    let git = (try { git-info } catch { "" })
    if $git != "" { commandline set-prompt ($left + $git + $suffix) }
  } | ignore
  $left + $suffix
}
$env.PROMPT_COMMAND_RIGHT = ""
$env.PROMPT_INDICATOR_VI_INSERT = {||
  let color = if $env.LAST_EXIT_CODE == 0 { $theme.green } else { $theme.red }
  $"(ansi $color)(ansi attr_bold)λ(ansi reset) "
}
$env.PROMPT_INDICATOR_VI_NORMAL = $env.PROMPT_INDICATOR_VI_INSERT
