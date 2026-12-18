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

vim.api.nvim_create_autocmd({ "BufReadPre", "BufNewFile", "StdinReadPre" }, {
  once = true,
  callback = function()
    vim.lsp.config("tinymist", {
      on_attach = function(_, buf)
        vim.lsp.semantic_tokens.enable(false, { bufnr = buf })
        vim.lsp.document_color.enable(false, { bufnr = buf })
      end,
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
  end,
})

vim.api.nvim_create_autocmd({ "BufReadPre", "BufNewFile" }, {
  pattern = "*.lean",
  once = true,
  callback = function()
    vim.cmd.packadd("lean.nvim")
    require("lean").setup({ mappings = true })
  end,
})

-- Disable LSP logging (deferred to avoid loading vim.lsp at startup)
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
