local buf = vim.api.nvim_get_current_buf()
vim.b.minicompletion_config = {
  fallback_action = function()
    -- Omnifunc temporarily removes the prefix. Wait for Neovim to restore it.
    vim.schedule(function()
      if vim.api.nvim_get_current_buf() ~= buf or vim.fn.mode() ~= "i" or vim.fn.pumvisible() == 1 then return end
      local before = vim.api.nvim_get_current_line():sub(1, vim.fn.col(".") - 1)
      -- A digit in a formula can trigger dozens of buffer matches. For other
      -- prefixes, keep Mini's exact fallback sequence, including both Ctrl-Gs.
      if vim.fn.matchstr(before, [[\k*$]]):match("^%d+$") then return end
      vim.api.nvim_feedkeys(vim.keycode("<C-g><C-g><C-n>"), "n", false)
    end)
  end,
}

require("mini.pairs").map_buf(0, "i", "$", {
  action = "closeopen",
  pair = "$$",
  neigh_pattern = "[^\\].",
  register = { cr = true },
})
vim.keymap.set("n", "<leader>cp", "<cmd>TypstPreviewToggle<cr>", { buffer = true, desc = "Toggle Typst preview" })
vim.keymap.set("n", "<leader>cP", function()
  local client = vim.lsp.get_clients({ bufnr = 0, name = "tinymist" })[1]
  if not client then return vim.notify("Tinymist is not attached", vim.log.levels.WARN) end
  client:exec_cmd({ title = "Pin main", command = "tinymist.pinMain", arguments = { vim.api.nvim_buf_get_name(0) } })
end, { buffer = true, desc = "Pin main file" })

vim.api.nvim_buf_create_user_command(
  0,
  "Preamble",
  function() require("util.typst").preamble() end,
  { desc = "Insert course preamble" }
)
vim.api.nvim_buf_create_user_command(
  0,
  "MyTable",
  function(opts) require("util.typst").my_table(opts) end,
  { nargs = "+", desc = "Insert a Typst table (e.g. :MyTable 7 3)" }
)

require("util.undo_ftplugin")(
  "unlet! b:minicompletion_config | delcommand -buffer MyTable | delcommand -buffer Preamble"
    .. " | nunmap <buffer> <leader>cp| nunmap <buffer> <leader>cP| call v:lua.MiniPairs.unmap_buf(0, 'i', '$', '$$')"
)
