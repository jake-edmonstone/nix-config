local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
  local lazyrepo = "https://github.com/folke/lazy.nvim.git"
  local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
      { out, "WarningMsg" },
      { "\nPress any key to exit..." },
    }, true, {})
    vim.fn.getchar()
    os.exit(1)
  end
  -- Also bootstrap LazyVim so its init (which loads options.lua) runs during the
  -- first Plugin.load() — before install_missing() opens a float and steals focus.
  -- If this fails, install_missing() will clone it, just with the cosmetic issue.
  vim.fn.system({ "git", "clone", "--filter=blob:none",
    "https://github.com/LazyVim/LazyVim.git", vim.fn.stdpath("data") .. "/lazy/LazyVim" })
end

vim.opt.rtp:prepend(lazypath)

vim.api.nvim_create_autocmd("User", {
  pattern = "LazyVimStarted",
  once = true,
  callback = function()
    if vim.fn.argc(-1) == 0 and vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) == "" then
      local buf = vim.api.nvim_get_current_buf()
      local stats = require("lazy").stats()
      vim.b[buf].startup_footer = {
        text = ("Neovim loaded %d/%d plugins in %.2f ms"):format(stats.loaded, stats.count, stats.startuptime),
        tick = vim.api.nvim_buf_get_changedtick(buf),
      }
      vim.api.nvim_create_autocmd("BufLeave", {
        buffer = buf,
        once = true,
        callback = function()
          vim.b[buf].startup_footer = nil
        end,
      })
    end
  end,
})

require("lazy").setup({
  spec = {
    -- add LazyVim and import its plugins
    { "LazyVim/LazyVim", import = "lazyvim.plugins" },
    -- import/override with your plugins
    { import = "plugins" },
  },
  defaults = {
    -- By default, only LazyVim plugins will be lazy-loaded. Your custom plugins will load during startup.
    -- If you know what you're doing, you can set this to `true` to have all your custom plugins lazy-loaded by default.
    lazy = false,
    -- It's recommended to leave version=false for now, since a lot the plugin that support versioning,
    -- have outdated releases, which may break your Neovim install.
    version = false, -- always use the latest git commit
    -- version = "*", -- try installing the latest stable version for plugins that support semver
  },
  install = { colorscheme = { vim.g.theme_mode == "light" and "catppuccin-latte" or "dracula" } },
  -- Plugins are Git-pinned via lazy-lock.json; runtime update checks + mtime
  -- polling are noise here and pull in lazy.view.commands/lazy.manage at startup.
  checker = { enabled = false },
  change_detection = { enabled = false, notify = false },
  -- No plugins in this config require luarocks; disabling skips the hererocks
  -- install attempt and silences the ERROR in :checkhealth.
  rocks = { enabled = false },
  performance = {
    rtp = {
      -- disable some rtp plugins
      disabled_plugins = {
        "gzip",
        "netrwPlugin",
        "tarPlugin",
        "tohtml",
        "tutor",
        "zipPlugin",
      },
    },
  },
  ui = {
    border = "rounded",
  },
})
