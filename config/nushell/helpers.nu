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
      ^$carapace $spans.0 nushell ...$spans | from json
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
