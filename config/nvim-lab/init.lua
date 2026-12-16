vim.loader.enable()
if vim.env.TERM_PROGRAM == "rex" and vim.env.OSC7577_TOKEN then
  require("config.rex_resume")
end

-- Ignore parsers and plugins left over from the pre-Nix lab.
local site = vim.fn.stdpath("data") .. "/site"
for _, opt in ipairs({ vim.opt.rtp, vim.opt.packpath }) do
  opt:remove({ site, site .. "/after" })
end
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"
vim.g.loaded_netrwPlugin = 1

require("config.options")
require("config.autocmds")
require("config.colorscheme")
require("config.ui")
require("config.tabline")
require("config.statusline")
require("config.editor")
require("config.files")
require("config.completion")
require("config.lsp")
require("config.treesitter")
require("config.formatting")
require("config.keymaps")
