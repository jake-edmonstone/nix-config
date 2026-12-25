local augroup = vim.api.nvim_create_augroup("UserConfig", { clear = true })

require("mini.misc").setup_restore_cursor()

vim.api.nvim_create_autocmd("TextYankPost", {
  group = augroup,
  callback = function() vim.hl.hl_op() end,
})

local prose = { text = true, plaintex = true, typst = true, gitcommit = true, markdown = true }
vim.api.nvim_create_autocmd({ "FileType", "BufWinEnter" }, {
  group = augroup,
  callback = function(ev)
    local b = vim.b[ev.buf]
    if b.spell_initialized or not prose[vim.bo[ev.buf].filetype] then return end
    -- Defer dictionary loading. Leave hidden buffers unmarked so BufWinEnter retries.
    vim.schedule(function()
      if not vim.api.nvim_buf_is_loaded(ev.buf) or b.spell_initialized then return end
      if not prose[vim.bo[ev.buf].filetype] then return end
      for _, win in ipairs(vim.fn.win_findbuf(ev.buf)) do
        vim.wo[win][0].spell = true
        b.spell_initialized = true
      end
    end)
  end,
})

-- Don't auto-insert comment leaders on Enter or o/O
vim.api.nvim_create_autocmd("FileType", {
  group = augroup,
  callback = function() vim.opt_local.formatoptions:remove({ "r", "o" }) end,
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
  callback = function(args) vim.keymap.set("n", "q", "<cmd>close<cr>", { buf = args.buf, silent = true }) end,
})
