local M = {}

-- MiniFiles conceals /id/ and the separator after the icon. Extmarks use byte offsets.
function M.offsets(line)
  local prefix, name = line:match("^/%d+/().-/()")
  if prefix then return prefix - 1, name - 1 end
end

-- Newly typed rows have no filesystem identity until synchronization.
function M.iter(buf)
  local files = require("mini.files")
  local row, count = 0, vim.api.nvim_buf_line_count(buf)
  return function()
    while row < count do
      row = row + 1
      local entry = files.get_fs_entry(buf, row)
      if entry then
        return entry, row
      end
    end
  end
end

return M
