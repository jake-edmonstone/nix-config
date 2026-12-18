-- Newly typed rows have no filesystem identity until synchronization.
return function(buf)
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
