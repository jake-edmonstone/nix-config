local function map(key, rhs, desc, modes)
  vim.keymap.set(modes or "n", key, rhs, { desc = desc, silent = true })
end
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
map("<leader>qq", "<cmd>qa<cr>", "Quit all")
map("<Esc>", "<cmd>nohlsearch<cr><Esc>", "Clear search")
map("<C-s>", "<cmd>write<cr>", "Save", { "n", "x" })
map("<leader>cd", vim.diagnostic.open_float, "Line diagnostics")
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
