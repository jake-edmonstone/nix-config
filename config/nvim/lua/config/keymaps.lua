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

for key, action in pairs({
  ["<space>"] = "files",
  fr = "recent",
  fb = "buffers",
  sg = "grep",
  sw = "grep_word",
  sS = "lsp_workspace_symbols",
  sh = "help",
  sk = "keymaps",
  sb = "lines",
  sr = "resume",
  sd = "diagnostics",
  sD = "diagnostics_buffer",
  sc = "command_history",
  sC = "commands",
  sM = "man",
  gs = "git_status",
  gd = "git_diff",
  gc = "git_log",
  gf = "git_log_file",
  gb = "git_branches",
}) do
  map("<leader>" .. key, function()
    Snacks.picker[action]()
  end, (action:gsub("_", " ")))
end

vim.keymap.set("n", "<leader>sF", function()
  Snacks.picker.grep({ cwd = vim.fs.dirname(vim.api.nvim_buf_get_name(0)) })
end, { desc = "Search current file directory" })

vim.keymap.set("x", "<leader><space>", function()
  Snacks.picker.files({ pattern = Snacks.picker.util.visual().text })
end, { desc = "Find files (selection)" })

vim.keymap.set("x", "<leader>sg", function()
  Snacks.picker.grep({ search = Snacks.picker.util.visual().text })
end, { desc = "Grep (selection)" })

vim.keymap.set("x", "<leader>sF", function()
  Snacks.picker.grep({ search = Snacks.picker.util.visual().text, cwd = vim.fs.dirname(vim.api.nvim_buf_get_name(0)) })
end, { desc = "Search current file directory (selection)" })

map("<leader>gD", function()
  Snacks.picker.git_diff({ base = "origin", group = true })
end, "Diff against origin")
map("<leader>gg", function()
  Snacks.lazygit()
end, "LazyGit")
map("<leader>go", function()
  MiniDiff.toggle_overlay(0)
end, "Diff overlay")
Snacks.toggle.inlay_hints():map("<leader>uh")
Snacks.toggle.diagnostics():map("<leader>ud")
Snacks.toggle.option("spell", { name = "Spelling" }):map("<leader>us")
Snacks.toggle.option("wrap"):map("<leader>uw")
Snacks.toggle.option("relativenumber"):map("<leader>uL")
map("<leader>uG", function()
  MiniDiff.toggle(0)
end, "Toggle buffer diff")
map("<leader>xx", "<cmd>Trouble diagnostics toggle<cr>", "Diagnostics")
map("<leader>xX", "<cmd>Trouble diagnostics toggle filter.buf=0<cr>", "Buffer diagnostics")
map("<leader>xq", "<cmd>Trouble qflist toggle<cr>", "Quickfix")
map("<leader>xl", "<cmd>Trouble loclist toggle<cr>", "Location list")
map("<leader>cs", "<cmd>Trouble symbols toggle<cr>", "Symbols")
map("<leader>xt", "<cmd>Trouble todo toggle<cr>", "Todos")
map("<leader>st", function()
  Snacks.picker.todo_comments()
end, "Find todos")
map("]t", function()
  require("todo-comments").jump_next()
end, "Next todo")
map("[t", function()
  require("todo-comments").jump_prev()
end, "Previous todo")
map("<leader>bd", function()
  Snacks.bufdelete()
end, "Delete buffer")
map("<leader>bo", function()
  Snacks.bufdelete.other()
end, "Delete other buffers")
map("<Esc>", "<cmd>nohlsearch<cr><Esc>", "Clear search")
-- Keep the native gr prefix free for rename, code actions and navigation.
for key, action in pairs({
  gd = "lsp_definitions",
  gD = "lsp_declarations",
  gO = "lsp_symbols",
  grr = "lsp_references",
  gri = "lsp_implementations",
  grt = "lsp_type_definitions",
}) do
  map(key, function()
    Snacks.picker[action]()
  end, (action:gsub("_", " ")))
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
