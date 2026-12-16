return {
  settings = {
    Lua = {
      runtime = { version = "LuaJIT" },
      diagnostics = { globals = { "vim", "Snacks" } },
      workspace = { checkThirdParty = false, library = { vim.env.VIMRUNTIME .. "/lua/vim" } },
    },
  },
}
