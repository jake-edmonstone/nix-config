vim.bo.shiftwidth = 4
vim.bo.tabstop = 4
vim.bo.softtabstop = 4
vim.bo.expandtab = true

-- Runtime xml.vim sets xmlcomplete#CompleteTags but omits it from its undo.
require("util.undo_ftplugin")("setlocal shiftwidth< tabstop< softtabstop< expandtab< omnifunc<")
