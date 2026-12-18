local function map(key, rhs, desc, modes)
  vim.keymap.set(modes or "n", key, rhs, { desc = desc, silent = true })
end

-- move cursor back after yank in visual mode
vim.keymap.set("x", "y", "ygv<Esc>", { silent = true, desc = "Yank without moving cursor" })

-- make changing in any mode not replace register
vim.keymap.set({ "n", "x" }, "c", '"_c', { silent = true, desc = "Change (black hole)" })
vim.keymap.set({ "n", "x" }, "C", '"_C', { silent = true, desc = "Change to EOL (black hole)" })
vim.keymap.set("n", "x", '"_x', { silent = true, desc = "Delete char (black hole)" })
vim.keymap.set("n", "X", '"_X', { silent = true, desc = "Backspace (black hole)" })

for _, key in ipairs({ "j", "k" }) do
  vim.keymap.set({ "n", "x" }, key, function()
    return vim.v.count == 0 and "g" .. key or key
  end, { expr = true, silent = true })
end

-- indent entire file preserving cursor position
vim.keymap.set("n", "==", function()
  local cur = vim.api.nvim_win_get_cursor(0)
  vim.cmd.normal({ "gg=G", bang = true })
  vim.api.nvim_win_set_cursor(0, cur)
end, { desc = "Indent whole file", silent = true })

-- Spell fix: single key, replaces ZZ/ZQ which are redundant with :w/:q
vim.keymap.set("n", "Z", "1z=", { silent = true, desc = "Replace with first spelling suggestion" })

-- center cursor after half-page scroll
vim.keymap.set("n", "<C-u>", "<C-u>zz", { silent = true, desc = "Half-page up (centered)" })
vim.keymap.set("n", "<C-d>", "<C-d>zz", { silent = true, desc = "Half-page down (centered)" })

-- async git conflict markers to quickfix
vim.keymap.set("n", "<leader>gq", function()
  vim.system(
    { "git", "diff", "--check", "--relative" },
    { text = true },
    vim.schedule_wrap(function(result)
      vim.fn.setqflist({}, " ", {
        title = "Git Conflicts",
        lines = vim.split(result.stdout or "", "\n"),
        efm = "%f:%l: %m",
      })
      vim.cmd("copen")
    end)
  )
end, { desc = "Git conflicts to quickfix" })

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
map_search("<leader>sg", pick.builtin.grep_live, "Grep")
map_search("<leader>sF", function()
  pick.builtin.grep_live(nil, { source = { cwd = vim.fs.dirname(vim.api.nvim_buf_get_name(0)) } })
end, "Search current file directory")
map("<leader>sw", function()
  pick.builtin.grep({ pattern = vim.fn.expand("<cword>"), method = "plain" })
end, "Grep word")
map("<leader>fb", pick.builtin.buffers, "Buffers")
map("<leader>fr", extra.oldfiles, "Recent files")
map("<leader>sh", pick.builtin.help, "Help")
map("<leader>sk", extra.keymaps, "Keymaps")
map("<leader>sb", function() extra.buf_lines({ scope = "current" }) end, "Buffer lines")
map("<leader>sr", pick.builtin.resume, "Resume picker")
map("<leader>sd", extra.diagnostic, "Diagnostics")
map("<leader>sD", function() extra.diagnostic({ scope = "current" }) end, "Buffer diagnostics")
map("<leader>sc", function() extra.history({ scope = ":" }) end, "Command history")
map("<leader>sC", extra.commands, "Commands")
map("<leader>sM", extra.manpages, "Man pages")

map("<leader>gs", function() require("util.git_status").pick() end, "Git status")
map("<leader>gd", extra.git_hunks, "Unstaged Git hunks")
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
map("<leader>xx", "<cmd>Trouble diagnostics toggle<cr>", "Diagnostics")
map("<leader>xX", "<cmd>Trouble diagnostics toggle filter.buf=0<cr>", "Buffer diagnostics")
map("<leader>xq", "<cmd>Trouble qflist toggle<cr>", "Quickfix")
map("<leader>xl", "<cmd>Trouble loclist toggle<cr>", "Location list")
map("<leader>cs", "<cmd>Trouble symbols toggle<cr>", "Symbols")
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
-- Keep the native gr prefix free for rename, code actions and navigation.
for key, scope in pairs({
  gd = "definition",
  gD = "declaration",
  gO = "document_symbol",
  grr = "references",
  gri = "implementation",
  grt = "type_definition",
  ["<leader>sS"] = "workspace_symbol_live",
}) do
  map(key, function()
    extra.lsp({ scope = scope })
  end, "LSP " .. scope:gsub("_", " "))
end
for k, context in pairs({ i = "", c = "@cursor: ", b = "@buffer: ", d = "@diagnostic" }) do
  map("<leader>a" .. k, function()
    require("util.prompt").ask(context)
  end, "Prompt " .. context)
end
map("<leader>ai", function()
  require("util.prompt").ask("@selection: ")
end, "Prompt about selection", "x")
map("<leader>ap", function()
  require("util.prompt").select_prompt()
end, "Select prompt", { "n", "x" })
