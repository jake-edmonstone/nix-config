-- Compare a new buffer in a warm process to the original launch.
return function(b)
  local api = vim.api
  local ft = vim.bo.filetype
  local original = api.nvim_buf_get_name(0)
  local copy = "second." .. vim.fn.expand("%:e")
  assert(vim.uv.fs_copyfile(original, copy))
  b.measure(ft .. ".second_file", 1, function()
    vim.cmd.edit(copy)
    vim.cmd.redraw()
  end)
  assert(vim.bo.filetype == ft and api.nvim_buf_get_name(0) ~= original)
  if ft ~= "cpp" then return end
  api.nvim_buf_set_lines(0, 0, -1, false, { "", "int first() { return 1; }", "", "int second() { return 2; }" })
  for i, name in ipairs({ "first", "next" }) do
    b.measure("cpp." .. name .. "_motion", 1, function()
      vim.cmd("normal ]f")
      vim.cmd.redraw()
    end)
    assert(vim.fn.line(".") == 2 * i, "expected ]f to reach function " .. i)
  end
end
