vim.api.nvim_buf_create_user_command(0, "MyTable", function(opts)
  local rows, cols = tonumber(opts.fargs[1]), tonumber(opts.fargs[2])
  if #opts.fargs ~= 2 or not rows or not cols
    or rows < 1 or cols < 1 or rows % 1 ~= 0 or cols % 1 ~= 0 or rows * cols > 10000
  then
    vim.notify("Usage: :MyTable 7 3 (rows columns, 1 to 10000 cells)", vim.log.levels.WARN)
    return
  end

  local line = vim.api.nvim_get_current_line()
  local indent = line:match("^%s*")
  local row = indent .. "  (" .. string.rep("$$", cols, ", ") .. "),"
  local lines = { indent .. "#my-table((" }
  for _ = 1, rows do
    lines[#lines + 1] = row
  end
  lines[#lines + 1] = indent .. "))"

  -- Replace a blank line, otherwise insert below the current line.
  local last = vim.fn.line(".")
  local first = line == indent and last - 1 or last
  vim.api.nvim_buf_set_lines(0, first, last, false, lines)
  vim.api.nvim_win_set_cursor(0, { first + 2, #indent + 4 })
end, { nargs = "+", desc = "Insert a Typst table (e.g. :MyTable 7 3)" })

vim.b.undo_ftplugin = (vim.b.undo_ftplugin and vim.b.undo_ftplugin .. " | " or "")
  .. "delcommand -buffer MyTable"
