vim.o.complete = ".,w"
vim.o.completeopt = { "menuone", "noselect", "fuzzy" }
vim.o.pumheight = 10
vim.o.pummaxwidth = 60
vim.o.completeitemalign = "kind,abbr,menu"

-- MiniIcons.tweak_lsp_kind() would also replace document symbol names.
local kinds = require("vim.lsp.protocol").CompletionItemKind
for id, name in pairs(kinds) do
  if type(id) == "number" then
    kinds[id] = MiniIcons.get("lsp", name)
  end
end

require("mini.completion").setup({
  delay = { completion = 5 },
  lsp_completion = { source_func = "omnifunc", auto_setup = false },
})
vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(ev)
    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    if client and client:supports_method("textDocument/completion", ev.buf) then
      vim.bo[ev.buf].omnifunc = "v:lua.MiniCompletion.completefunc_lsp"
    end
  end,
})

vim.keymap.set("i", "<Tab>", function()
  if vim.fn.pumvisible() == 0 then
    return "<Tab>"
  end
  return vim.fn.complete_info({ "selected" }).selected == -1 and "<C-n><C-y>" or "<C-y>"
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
