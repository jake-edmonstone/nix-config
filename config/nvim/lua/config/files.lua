local files = require("mini.files")
files.setup({
  windows = { preview = true, width_focus = 30, width_preview = 30 },
  mappings = {
    go_in = "<Tab>",
    go_in_plus = "<Enter>",
    go_out = "-",
    go_out_plus = "",
  },
})
require("util.mini-files.git").setup()
require("util.mini-files.symlinks").setup()

vim.api.nvim_create_autocmd("User", {
  pattern = "MiniPickStart",
  callback = function()
    local explorer = files.get_explorer_state()
    local picker = vim.api.nvim_get_current_win()
    if explorer and files.close() and vim.api.nvim_win_is_valid(explorer.target_window) then
      -- Closing MiniFiles focuses its target, which would dismiss MiniPick.
      vim.api.nvim_set_current_win(picker)
      MiniPick.set_picker_target_window(explorer.target_window)
    end
  end,
})

vim.keymap.set("n", "<leader>e", function()
  if files.close() then
    return
  end
  local path = vim.api.nvim_buf_get_name(0)
  files.open(vim.uv.fs_stat(path) and path or vim.uv.cwd(), true)
end, { desc = "Files at current file" })
vim.keymap.set("n", "<leader>E", function()
  if not files.close() then
    files.open(vim.uv.cwd(), true)
  end
end, { desc = "Files at cwd" })
