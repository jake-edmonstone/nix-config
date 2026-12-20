local safely = require("mini.misc").safely

vim.diagnostic.config({
  severity_sort = true,
  signs = {
    priority = 210, -- Show diagnostics over mini.diff signs on the same line.
    text = {
      [vim.diagnostic.severity.ERROR] = "",
      [vim.diagnostic.severity.WARN] = "",
      [vim.diagnostic.severity.INFO] = "",
      [vim.diagnostic.severity.HINT] = "󰌵",
    },
  },
})

vim.lsp.enable({
  "tinymist",
  "lua_ls",
  "nil_ls",
  "pyright",
  "ruff",
  "bashls",
  "clangd",
  "jsonls",
  "html",
  "cssls",
  "ts_ls",
})

safely("event:BufReadPre,BufNewFile~*.lean", function()
  vim.cmd.packadd("lean.nvim")
  require("lean").setup({ mappings = true })
end)

-- Disable logging once the first client attaches.
vim.api.nvim_create_autocmd("LspAttach", {
  once = true,
  callback = function()
    vim.lsp.log.set_level("off")
  end,
})

vim.api.nvim_create_autocmd("LspProgress", {
  pattern = { "begin", "report", "end" },
  callback = function(ev)
    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    if not client then return end
    local params = ev.data.params
    local value = params.value
    local done = value.kind == "end"
    vim.api.nvim_echo({ { value.message or (done and "done" or "") } }, false, {
      id = ("lsp.%d.%s"):format(client.id, params.token),
      kind = "progress",
      source = "vim.lsp",
      title = client.name .. (value.title and ": " .. value.title or ""),
      status = done and "success" or "running",
      percent = value.percentage,
    })
  end,
})
