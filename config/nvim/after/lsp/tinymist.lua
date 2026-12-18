return {
  settings = { formatterMode = "typstyle" },
  on_attach = function(_, buf)
    vim.lsp.semantic_tokens.enable(false, { bufnr = buf })
    vim.lsp.document_color.enable(false, { bufnr = buf })
  end,
}
