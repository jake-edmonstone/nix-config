vim.o.shell = "nu"
vim.o.shellcmdflag = "--stdin --no-newline -c"
-- Capture both ripgrep's stdout and compiler diagnostics on stderr.
vim.o.shellredir = "out+err> %s"
vim.o.shellpipe = "out+err> %s"

vim.o.exrc = true
vim.o.spellfile = { vim.fn.stdpath("data") .. "/spell/en.utf-8.add" }
vim.o.winborder = "rounded"
vim.o.pumborder = "none"
vim.o.number = true
vim.o.numberwidth = 2
vim.o.clipboard = "unnamedplus"

-- Over SSH, route the + register through OSC 52 directly. Nvim's auto-fallback
-- is skipped when 'clipboard' is set; the terminal receives the escape and
-- writes to the local clipboard.
if vim.env.SSH_TTY then
  vim.g.clipboard = "osc52"
end

-- blinking block in normal, blinking bar in insert, horizontal in replace
vim.o.guicursor =
  "n-v-c-sm:block-blinkwait700-blinkon400-blinkoff250,i-ci-ve:ver25-blinkwait700-blinkon400-blinkoff250,r-cr-o:hor20"

vim.o.ignorecase = true
vim.o.smartcase = true
vim.opt.wildoptions:append("fuzzy")
vim.o.expandtab = true
vim.o.shiftwidth = 2
vim.o.tabstop = 2
vim.o.shiftround = true
vim.o.signcolumn = "yes"
vim.o.cursorline = true
vim.o.scrolloff = 4
vim.o.linebreak = true
vim.o.breakindent = true
vim.o.splitbelow = true
vim.o.splitright = true
vim.o.undofile = true
vim.o.timeoutlen = 300
vim.o.showmode = false
vim.o.laststatus = 3
vim.o.cmdheight = 0
vim.o.confirm = true
vim.o.termguicolors = true
