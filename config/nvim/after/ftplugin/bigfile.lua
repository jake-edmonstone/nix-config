vim.b.minicompletion_disable = true
vim.b.minidiff_disable = true
vim.b.undo_ftplugin = (vim.b.undo_ftplugin and vim.b.undo_ftplugin .. " | " or "")
  .. "unlet! b:minicompletion_disable b:minidiff_disable"
