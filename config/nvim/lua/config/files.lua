local files = require("mini.files")
files.setup({
  windows = { preview = true, width_focus = 30, width_preview = 30 },
  options = { use_as_default_explorer = true },
  mappings = {
    close = "q",
    go_in = "<Tab>",
    go_in_plus = "<Enter>",
    go_out = "-",
    go_out_plus = "",
    mark_goto = "'",
    mark_set = "m",
    reset = "<BS>",
    reveal_cwd = "@",
    show_help = "g?",
    synchronize = "=",
    trim_left = "<",
    trim_right = ">",
  },
})
require("util.mini-files.git").setup()
require("util.mini-files.symlinks").setup()

vim.api.nvim_create_autocmd("User", {
  pattern = "MiniPickStart",
  callback = function()
    local explorer = files.get_explorer_state()
    if explorer and files.close() and vim.api.nvim_win_is_valid(explorer.target_window) then
      MiniPick.set_picker_target_window(explorer.target_window)
    end
  end,
})

vim.keymap.set("n", "<leader>o", function()
  if files.close() then
    return
  end
  local path = vim.api.nvim_buf_get_name(0)
  files.open(vim.uv.fs_stat(path) and path or vim.uv.cwd(), true)
end, { desc = "Files at current file" })
vim.keymap.set("n", "<leader>O", function()
  if not files.close() then
    files.open(vim.uv.cwd(), true)
  end
end, { desc = "Files at cwd" })
