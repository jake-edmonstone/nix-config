-- Exercise the FileType sequence from :restart before scheduled setup runs.
local ok, err = pcall(function()
  vim.bo.filetype = "typst"
  assert(vim.fn.maparg("$", "i", false, true).buffer == 1)
  vim.bo.filetype = "typst"
  assert(vim.fn.maparg("$", "i", false, true).buffer == 1)
  vim.bo.filetype = "text"
  assert(vim.fn.maparg("$", "i", false, true).buffer ~= 1)
  vim.bo.filetype = "bigfile"
  assert(vim.b.minicompletion_disable and vim.b.minidiff_disable)
  vim.bo.filetype = "text"
  assert(not vim.b.minicompletion_disable and not vim.b.minidiff_disable)

  local initial = vim.api.nvim_get_current_win()
  vim.cmd("vsplit tests/README.md")
  local drained = false
  vim.schedule(function() drained = true end)
  assert(vim.wait(1000, function() return drained end))
  assert(vim.api.nvim_win_is_valid(initial), "cleanup closed an intentional split")
end)
if not ok then
  vim.api.nvim_err_writeln(tostring(err))
  vim.cmd.cquit()
end
