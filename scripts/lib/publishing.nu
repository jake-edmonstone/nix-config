export def work-root [] {
  $env.TYPST_ROOT? | default ($env.HOME | path join work) | path expand
}

export def website-root [] {
  $env.HOME | path join projects jake-edmonstone.github.io
}

def commit [repo: path, message: string, paths: list<string>] {
  git -C $repo add -- ...$paths
  let diff = (git -C $repo diff --cached --quiet -- ...$paths | complete)
  match $diff.exit_code {
    0 => {}
    1 => { git -C $repo commit --only -m $message -- ...$paths }
    _ => { error make {msg: $diff.stderr} }
  }
}

export def publish [
  docs: table
  sources: list<string>
  work_message: string
  site_message: string
  --website
] {
  let work = (work-root)
  let site = (website-root)
  let date = (date now | format date "%Y-%m-%d")
  let flags = if $website { ["--input" "target=website"] } else { [] }
  let tmp = (mktemp -d)
  try {
    # Don't replace any published PDF until all compilations succeed.
    for doc in $docs {
      print $"Compiling ($doc.source)..."
      typst compile --root $work ...$flags ($work | path join $doc.source) ($tmp | path join $doc.pdf)
    }
    for doc in $docs {
      cp ($tmp | path join $doc.pdf) ($site | path join $doc.destination)
    }
  } finally {
    ^trash $tmp
  }

  commit $work $"($work_message) ($date)" $sources
  commit $site $"($site_message) ($date)" $docs.destination
  git -C $work push
  git -C $site push
}
