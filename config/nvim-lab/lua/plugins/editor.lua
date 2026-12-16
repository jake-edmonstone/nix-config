if vim.env.TERM_PROGRAM == "rex" then
  -- TODO: remove once Snacks recognizes Rex (see TECH_DEBT.md).
  vim.env.SNACKS_GHOSTTY = "true"
end
require("snacks").setup({
  image = { enabled = true },
  picker = { enabled = true, hidden = true, win = { preview = { wo = { wrap = true } } } },
  styles = { win = { border = "rounded" }, lazygit = { border = "rounded" } },
})

require("mini.icons").setup()
MiniIcons.mock_nvim_web_devicons()
require("plugins.bars")
require("mini.diff").setup({
  mappings = { textobject = "ih" },
  view = { style = "sign", signs = { add = "▎", change = "▎", delete = "" } },
})
require("mini.git").setup()
local ai = require("mini.ai")
ai.setup({
  mappings = { around_next = "", inside_next = "" },
  n_lines = 500,
  custom_textobjects = {
    f = ai.gen_spec.treesitter({ a = "@function.outer", i = "@function.inner" }),
    c = ai.gen_spec.treesitter({ a = "@class.outer", i = "@class.inner" }),
    o = ai.gen_spec.treesitter({
      a = { "@block.outer", "@conditional.outer", "@loop.outer" },
      i = { "@block.inner", "@conditional.inner", "@loop.inner" },
    }),
    u = ai.gen_spec.function_call(),
    U = ai.gen_spec.function_call({ name_pattern = "[%w_]" }),
    d = { "%f[%d]%d+" },
  },
})
require("mini.surround").setup({
  mappings = {
    add = "gsa",
    delete = "gsd",
    find = "gsf",
    find_left = "gsF",
    highlight = "gsh",
    replace = "gsr",
  },
})
vim.keymap.set("n", "gsn", MiniSurround.update_n_lines, { desc = "Change surround search range" })
require("mini.pairs").setup()
require("todo-comments").setup()
require("trouble").setup()
local wk = require("which-key")
wk.setup()
for key, name in pairs({
  a = "AI",
  b = "Buffers",
  c = "Code",
  f = "Files",
  g = "Git",
  s = "Search",
  u = "UI",
  x = "Trouble",
}) do
  wk.add({ { "<leader>" .. key, group = name } })
end
