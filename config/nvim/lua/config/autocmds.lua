local augroup = vim.api.nvim_create_augroup("UserConfig", { clear = true })

require("mini.misc").setup_restore_cursor()

vim.api.nvim_create_autocmd("TextYankPost", {
  group = augroup,
  callback = function()
    vim.hl.hl_op()
  end,
})

vim.api.nvim_create_autocmd("FileType", {
  group = augroup,
  pattern = { "text", "plaintex", "typst", "gitcommit", "markdown" },
  callback = function(ev)
    if vim.wo.spell then return end
    local win = vim.api.nvim_get_current_win()
    -- First use loads the dictionary synchronously. Let the buffer draw first.
    vim.schedule(function()
      if not vim.api.nvim_win_is_valid(win) or vim.api.nvim_win_get_buf(win) ~= ev.buf then return end
      if vim.bo[ev.buf].filetype ~= ev.match or vim.wo[win].spell then return end

      vim.wo[win].spell = true
      local b = vim.b[ev.buf]
      b.undo_ftplugin = (b.undo_ftplugin and b.undo_ftplugin .. " | " or "") .. "setlocal nospell"
    end)
  end,
})

-- Don't auto-insert comment leaders on Enter or o/O
vim.api.nvim_create_autocmd("FileType", {
  group = augroup,
  callback = function()
    vim.opt_local.formatoptions:remove({ "r", "o" })
  end,
})

-- Clean up [No Name] buffer after a file is opened via --remote (e.g. lazygit)
local initial_buffer = vim.api.nvim_get_current_buf()
vim.api.nvim_create_autocmd("BufReadPost", {
  group = augroup,
  once = true,
  callback = function()
    vim.schedule(function()
      if
        vim.api.nvim_buf_is_valid(initial_buffer)
        and vim.api.nvim_buf_is_loaded(initial_buffer)
        and vim.api.nvim_buf_get_name(initial_buffer) == ""
        and vim.bo[initial_buffer].buftype == ""
        and not vim.bo[initial_buffer].modified
        and #vim.fn.win_findbuf(initial_buffer) == 0
      then
        vim.api.nvim_buf_delete(initial_buffer, {})
      end
    end)
  end,
})

-- q to close undo tree window
vim.api.nvim_create_autocmd("FileType", {
  group = augroup,
  pattern = "nvim-undotree",
  callback = function(args)
    vim.keymap.set("n", "q", "<cmd>close<cr>", { buf = args.buf, silent = true })
  end,
})
