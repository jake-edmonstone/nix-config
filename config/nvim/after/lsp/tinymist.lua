return {
  settings = { formatterMode = "typstyle" },
  on_attach = function(_, buf)
    -- Tree-sitter already highlights Typst. Skip the extra token and color
    -- requests after edits without disabling diagnostics or completion.
    vim.lsp.semantic_tokens.enable(false, { bufnr = buf })
    vim.lsp.document_color.enable(false, { bufnr = buf })
  end,
}
