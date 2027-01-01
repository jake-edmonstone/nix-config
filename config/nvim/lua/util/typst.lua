local M = {}

function M.preamble()
  local row = math.max(1, vim.api.nvim_win_get_cursor(0)[1])
  local first = vim.api.nvim_get_current_line() == "" and row - 1 or row
  vim.api.nvim_buf_set_lines(0, first, row, false, { '#import "../course-preamble.typ": *', "#show: preamble" })
  vim.api.nvim_win_set_cursor(0, { first + 2, 0 })
end

local function table_lines(rows, cols, indent)
  -- A single Typst array element needs a trailing comma.
  local cells = cols == 1 and "$$," or string.rep("$$", cols, ", ")
  local row = indent .. "  (" .. cells .. "),"
  local lines = { indent .. "#my-table((" }
  for _ = 1, rows do
    lines[#lines + 1] = row
  end
  lines[#lines + 1] = indent .. "))"
  return lines
end

function M.my_table(opts)
  local rows, cols = tonumber(opts.fargs[1]), tonumber(opts.fargs[2])
  if
    #opts.fargs ~= 2
    or not rows
    or not cols
    or rows < 1
    or cols < 1
    or rows % 1 ~= 0
    or cols % 1 ~= 0
    or rows * cols > 10000
  then
    vim.notify("Usage: :MyTable 7 3 (rows columns, 1 to 10000 cells)", vim.log.levels.WARN)
    return
  end

  local line = vim.api.nvim_get_current_line()
  local indent = line:match("^%s*")
  local lines = table_lines(rows, cols, indent)
  -- Replace a blank line, otherwise insert below the current line.
  local last = math.max(1, vim.api.nvim_win_get_cursor(0)[1])
  local first = line == indent and last - 1 or last
  vim.api.nvim_buf_set_lines(0, first, last, false, lines)
  vim.api.nvim_win_set_cursor(0, { first + 2, #indent + 4 })
end

return M
