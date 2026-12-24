local function map(key, rhs, desc, modes)
  vim.keymap.set(modes or "n", key, rhs, { desc = desc, silent = true })
end

-- move cursor back after yank in visual mode
vim.keymap.set("x", "y", "ygv<Esc>", { silent = true, desc = "Yank without moving cursor" })

-- Discard by default, but honor explicit registers like "ax and "bciw.
for _, key in ipairs({ "c", "C", "x", "X" }) do
  local modes = key:lower() == "c" and { "n", "x" } or "n"
  vim.keymap.set(modes, key, function()
    return vim.v.register == '"' and '"_' .. key or key
  end, { expr = true, silent = true })
end

for _, key in ipairs({ "j", "k" }) do
  vim.keymap.set({ "n", "x" }, key, function()
    return vim.v.count == 0 and "g" .. key or key
  end, { expr = true, silent = true })
end

-- Spell fix: single key, replaces ZZ/ZQ which are redundant with :w/:q
vim.keymap.set("n", "Z", "1z=", { silent = true, desc = "Replace with first spelling suggestion" })

-- center cursor after half-page scroll
vim.keymap.set("n", "<C-u>", "<C-u>zz", { silent = true, desc = "Half-page up (centered)" })
vim.keymap.set("n", "<C-d>", "<C-d>zz", { silent = true, desc = "Half-page down (centered)" })

map("<leader>gq", function() require("util.git_status").check() end, "Check unstaged diff")

vim.keymap.set("n", "U", function()
  vim.cmd.packadd("nvim.undotree") -- built-in optional plugin; load on first press
  require("undotree").open({ command = "50vnew" })
end, { desc = "Undo tree", silent = true })

local pick = require("mini.pick")
local extra = require("mini.extra").pickers

local function map_search(key, open, desc)
  map(key, open, desc)
  map(key, function()
    local lines = vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = vim.fn.mode() })
    local query = vim.fn.split(table.concat(lines, " "), [[\zs]])
    vim.schedule(function() pick.set_picker_query(query) end)
    open()
  end, desc .. " (selection)", "x")
end

map_search("<leader><space>", pick.builtin.files, "Find files")
local function location_options(cwd, source_buf)
  return { source = { cwd = cwd, show = require("util.pick").locations(source_buf) } }
end

map_search("<leader>sg", function() pick.builtin.grep_live(nil, location_options()) end, "Grep")
map_search("<leader>sF", function()
  pick.builtin.grep_live(nil, location_options(vim.fs.dirname(vim.api.nvim_buf_get_name(0))))
end, "Search current file directory")
map("<leader>sw", function()
  pick.builtin.grep({ pattern = vim.fn.expand("<cword>"), method = "plain" }, location_options())
end, "Grep word")
map("<leader>fb", pick.builtin.buffers, "Buffers")
map("<leader>fr", extra.visit_paths, "Visited files (cwd)")
map("<leader>fR", function() extra.visit_paths({ cwd = "" }) end, "Visited files (all)")
map("<leader>sh", pick.builtin.help, "Help")
map("<leader>sk", extra.keymaps, "Keymaps")
map("<leader>sb", function()
  extra.buf_lines({ scope = "current" }, location_options(nil, vim.api.nvim_get_current_buf()))
end, "Buffer lines")
map("<leader>sr", pick.builtin.resume, "Resume picker")
map("<leader>sd", function() extra.diagnostic({ scope = "current" }) end, "Buffer diagnostics")
map("<leader>sD", extra.diagnostic, "All diagnostics")
map("<leader>sc", function() extra.history({ scope = ":" }) end, "Command history")
map("<leader>sC", extra.commands, "Commands")
map("<leader>sM", extra.manpages, "Man pages")

map("<leader>gs", function() require("util.git_status").pick() end, "Git status")
map("<leader>gd", function()
  local render = require("util.pick")
  extra.git_hunks(nil, { source = { match = render.hunk_match(), show = render.hunks, preview = render.preview } })
end, "Unstaged Git hunks")
map("<leader>gc", extra.git_commits, "Git commits")
map("<leader>gf", function()
  extra.git_commits({ path = vim.api.nvim_buf_get_name(0) })
end, "File history")
map("<leader>gb", extra.git_branches, "Git branches")
map("<leader>go", function()
  MiniDiff.toggle_overlay(0)
end, "Diff overlay")
map("<leader>uh", function()
  local filter = { bufnr = 0 }
  vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled(filter), filter)
end, "Toggle inlay hints")
map("<leader>ud", function()
  vim.diagnostic.enable(not vim.diagnostic.is_enabled())
end, "Toggle diagnostics")
map("<leader>us", "<cmd>setlocal spell!<cr>", "Toggle spelling")
map("<leader>uw", "<cmd>setlocal wrap!<cr>", "Toggle wrap")
map("<leader>uL", "<cmd>setlocal relativenumber!<cr>", "Toggle relative numbers")
map("<leader>uG", function()
  MiniDiff.toggle(0)
end, "Toggle buffer diff")
map("<leader>bd", function()
  require("mini.bufremove").delete()
end, "Delete buffer")
map("<leader>bo", function()
  local current = vim.api.nvim_get_current_buf()
  for _, buf in ipairs(vim.fn.getbufinfo({ buflisted = 1 })) do
    if buf.bufnr ~= current and buf.changed == 0 then
      require("mini.bufremove").delete(buf.bufnr)
    end
  end
end, "Delete other buffers")
map("<Esc>", "<cmd>nohlsearch<cr><Esc>", "Clear search")
-- Overlay native motions only while a supporting client is attached.
local lsp_pickers = {
  gd = { "definition", "textDocument/definition" },
  gD = { "declaration", "textDocument/declaration" },
  gO = { "document_symbol", "textDocument/documentSymbol" },
  grr = { "references", "textDocument/references" },
  gri = { "implementation", "textDocument/implementation" },
  grt = { "type_definition", "textDocument/typeDefinition" },
  ["<leader>sS"] = { "workspace_symbol_live", "workspace/symbol" },
}
vim.api.nvim_create_autocmd({ "LspAttach", "LspDetach" }, {
  group = vim.api.nvim_create_augroup("LspPickers", { clear = true }),
  callback = function(ev)
    local clients = vim.lsp.get_clients({ bufnr = ev.buf })
    local departing = ev.event == "LspDetach" and ev.data.client_id
    vim.api.nvim_buf_call(ev.buf, function()
      for key, spec in pairs(lsp_pickers) do
        local scope, method = unpack(spec)
        local supported = vim.iter(clients):any(function(client)
          return client.id ~= departing and client:supports_method(method, ev.buf)
        end)
        local current = vim.fn.maparg(key, "n", false, true)
        local desc = "LSP " .. scope:gsub("_", " ")
        if supported and current.buffer ~= 1 then
          vim.keymap.set("n", key, function()
            local opts = not scope:find("symbol") and location_options() or nil
            extra.lsp({ scope = scope }, opts)
          end, { buffer = ev.buf, desc = desc })
        elseif not supported and current.buffer == 1 and current.desc == desc then
          vim.keymap.del("n", key, { buffer = ev.buf })
        end
      end
    end)
  end,
})
for k, context in pairs({ i = "", c = "@cursor: ", b = "@buffer: ", d = "@diagnostic" }) do
  map("<leader>a" .. k, function()
    require("util.prompt").ask(context)
  end, "Prompt " .. context)
end
map("<leader>ai", function()
  require("util.prompt").ask("@selection: ")
end, "Prompt about selection", "x")
