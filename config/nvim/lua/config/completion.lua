-- Keyword fallback runs while typing. Don't scan every hidden buffer of notes.
vim.o.complete = ".,w"
vim.o.completeopt = { "menuone", "noselect", "fuzzy" }
vim.o.pumheight = 10
vim.o.pummaxwidth = 60
vim.o.completeitemalign = "kind,abbr,menu"

-- MiniIcons.tweak_lsp_kind() would also replace document symbol names.
local kinds = require("vim.lsp.protocol").CompletionItemKind
for id, name in pairs(kinds) do
  if type(id) == "number" then kinds[id] = MiniIcons.get("lsp", name) end
end

require("mini.completion").setup({
  delay = { completion = 5 },
  lsp_completion = { source_func = "omnifunc", auto_setup = false },
})
vim.lsp.config("*", { capabilities = MiniCompletion.get_lsp_capabilities() })

local omnifunc = "v:lua.MiniCompletion.completefunc_lsp"
vim.api.nvim_create_autocmd({ "LspAttach", "LspDetach" }, {
  group = vim.api.nvim_create_augroup("LspCompletion", { clear = true }),
  callback = function(ev)
    local supported = vim
      .iter(require("util.lsp_clients")(ev))
      :any(function(client) return client:supports_method("textDocument/completion", ev.buf) end)
    local b, bo = vim.b[ev.buf], vim.bo[ev.buf]
    if supported and b.previous_omnifunc == nil then
      b.previous_omnifunc = bo.omnifunc
      bo.omnifunc = omnifunc
    elseif not supported and b.previous_omnifunc ~= nil then
      if bo.omnifunc == omnifunc then bo.omnifunc = b.previous_omnifunc end
      b.previous_omnifunc = nil
    end
  end,
})

local function tab(fallback)
  return function()
    if vim.fn.pumvisible() == 0 then return fallback end
    return vim.fn.complete_info({ "selected" }).selected == -1 and "<C-n><C-y>" or "<C-y>"
  end
end
vim.keymap.set("i", "<Tab>", tab("<Tab>"), { expr = true, desc = "Accept completion" })

local map = require("mini.keymap").map_multistep
map({ "i", "s" }, "<C-l>", { "vimsnippet_next" }, { desc = "Next snippet placeholder" })
map({ "i", "s" }, "<C-h>", { "vimsnippet_prev" }, { desc = "Previous snippet placeholder" })

return { tab = tab }
