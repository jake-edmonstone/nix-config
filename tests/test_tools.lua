for _, name in ipairs({ vim.o.shell, "rg", "fd", "git", "lua-language-server", "pyright-langserver" }) do
  assert(vim.fn.executable(name) == 1, "Missing from Neovim wrapper: " .. name)
end
