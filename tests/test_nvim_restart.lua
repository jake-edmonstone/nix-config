-- Exercise the FileType sequence from :restart before scheduled setup runs.
local ok, err = pcall(function()
  vim.bo.filetype = "typst"
  assert(vim.fn.maparg("$", "i", false, true).buffer == 1)
  vim.bo.filetype = "typst"
  assert(vim.fn.maparg("$", "i", false, true).buffer == 1)
  vim.bo.filetype = "text"
  assert(vim.fn.maparg("$", "i", false, true).buffer ~= 1)
end)
if not ok then
  vim.api.nvim_err_writeln(tostring(err))
  vim.cmd.cquit()
end
