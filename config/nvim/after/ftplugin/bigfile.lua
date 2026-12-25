vim.b.minicompletion_disable = true
vim.b.minidiff_disable = true
require("util.undo_ftplugin")("unlet! b:minicompletion_disable b:minidiff_disable")
