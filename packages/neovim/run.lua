-- A failed :luafile followed by :qa! can still return success.
local ok, err = xpcall(function()
  dofile(assert(vim.env.NVIM_SCRIPT))
end, debug.traceback)
if not ok then
  print(err)
  vim.cmd.cquit(1)
end
-- The caller queues :cquit in case this runner itself cannot load.
vim.cmd("qa!")
