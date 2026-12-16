vim.opt.completeopt = "menuone,noselect,fuzzy"
vim.o.pumheight = 10
vim.o.pummaxwidth = 60
vim.o.completeitemalign = "kind,abbr,menu"

-- MiniIcons.tweak_lsp_kind() would also replace document symbol names.
local kinds = vim.lsp.protocol.CompletionItemKind
for id, name in pairs(kinds) do
  if type(id) == "number" then
    kinds[id] = MiniIcons.get("lsp", name)
  end
end

require("mini.completion").setup({
  lsp_completion = { source_func = "omnifunc", auto_setup = true },
})
vim.keymap.set("i", "<Tab>", function()
  if vim.fn.pumvisible() == 0 then
    return "<Tab>"
  end
  return vim.fn.complete_info().selected == -1 and "<C-n><C-y>" or "<C-y>"
end, { expr = true, desc = "Accept completion" })
for key, direction in pairs({ ["<C-l>"] = 1, ["<C-h>"] = -1 }) do
  vim.keymap.set({ "i", "s" }, key, function()
    if not vim.snippet.active({ direction = direction }) then
      return key
    end
    vim.schedule(function()
      vim.snippet.jump(direction)
    end)
    return ""
  end, { expr = true, desc = "Jump snippet" })
end
