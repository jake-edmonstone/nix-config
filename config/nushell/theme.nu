$env.config.color_config = ($env.config.color_config | merge {
  header: { fg: $theme.purple attr: b }
  separator: $theme.comment
  row_index: $theme.comment
  string: $theme.foreground
  int: $theme.purple
  float: $theme.purple
  filesize: $theme.cyan
  datetime: $theme.orange
  duration: $theme.orange
  bool: $theme.pink
  nothing: $theme.comment
  hints: $theme.comment
  selection: { fg: $theme.foreground bg: $theme.selection }
  shape_internalcall: $theme.green
  shape_external_resolved: $theme.green
  shape_external: $theme.red
  shape_externalarg: $theme.foreground
  shape_keyword: $theme.pink
  shape_operator: $theme.pink
  shape_pipe: $theme.pink
  shape_redirection: $theme.cyan
  shape_flag: $theme.cyan
  shape_variable: $theme.purple
  shape_string: $theme.yellow
  shape_raw_string: $theme.yellow
  shape_directory: $theme.purple
  shape_filepath: $theme.foreground
  shape_globpattern: $theme.orange
  shape_garbage: { fg: $theme.red attr: u }
})

# Preserve Nu's menu layouts, sources and keybindings.
$env.config.menus = ($env.config.menus | update style {
  {
    text: $theme.foreground
    selected_text: { fg: $theme.background bg: $theme.purple attr: b }
    description_text: $theme.yellow
    match_text: { fg: $theme.cyan attr: b }
    selected_match_text: { fg: $theme.background bg: $theme.purple attr: bu }
  }
})
