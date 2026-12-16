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
require("plugins.colorscheme")
require("plugins.editor")
require("plugins.file-navigation")
require("plugins.completion")
require("plugins.lang")
require("plugins.formatting")
require("plugins.keymaps")
require("config.keymaps")
