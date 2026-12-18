local conform = require("conform")
conform.setup({
  default_format_opts = { lsp_format = "fallback" },
  formatters_by_ft = {
    c = { "clang-format" },
    cpp = { "clang-format" },
    lua = { "stylua" },
    python = { "ruff_organize_imports", "ruff_format" },
    sh = { "shfmt" },
    nix = { "nixfmt" },
    typst = { "typstyle", lsp_format = "prefer" },
  },
  format_on_save = function(buf)
    if not vim.g.disable_autoformat and not vim.b[buf].disable_autoformat then
      return { timeout_ms = 1500 }
    end
  end,
})
vim.keymap.set({ "n", "x" }, "<leader>cf", function()
  conform.format()
end, { desc = "Format" })
for lhs, scope in pairs({ uf = vim.g, uF = vim.b }) do
  vim.keymap.set("n", "<leader>" .. lhs, function()
    scope.disable_autoformat = not scope.disable_autoformat
    vim.notify(scope.disable_autoformat and "Autoformat off" or "Autoformat on")
  end, { desc = lhs == "uf" and "Toggle autoformat" or "Toggle buffer autoformat" })
end
