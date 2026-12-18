vim.opt.messagesopt:append("timeout:2000")
require("vim._core.ui2").enable({
  msg = { targets = "msg" },
})

if vim.env.TERM_PROGRAM == "rex" then
  -- TODO: remove once Snacks recognizes Rex (see TECH_DEBT.md).
  vim.env.SNACKS_GHOSTTY = "true"
end
require("snacks").setup({
  bigfile = { enabled = true },
  image = { enabled = true },
})

require("mini.icons").setup()
MiniIcons.mock_nvim_web_devicons()
require("mini.pick").setup({
  window = {
    config = function()
      local width = math.floor(vim.o.columns * 0.62)
      local height = math.floor(vim.o.lines * 0.62)
      return {
        anchor = "NW",
        width = width,
        height = height,
        row = math.floor((vim.o.lines - height - 2) / 2),
        col = math.floor((vim.o.columns - width - 2) / 2),
      }
    end,
  },
})
require("mini.extra").setup()

local statuscolumn = require("mini.statuscolumn")
statuscolumn.setup({
  content = statuscolumn.gen_content.main({
    { ltype = "virt", lnum = "•" },
    { ltype = "wrap", lnum = "↳" },
  }),
})

require("mini.misc").safely("later", function() require("trouble").setup() end)
require("mini.misc").safely("later", function()
  local clue = require("mini.clue")
  local gen = clue.gen_clues
  local clues = { gen.g(), gen.windows(), gen.square_brackets(), gen.z(), gen.marks(), gen.registers() }
  local triggers = { { mode = "n", keys = "<C-w>" } }
  for _, key in ipairs({ "<Leader>", "g", "[", "]", "z", "'", "`", '"' }) do
    table.insert(triggers, { mode = { "n", "x" }, keys = key })
  end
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
    table.insert(clues, { mode = { "n", "x" }, keys = "<Leader>" .. key, desc = "+" .. name })
  end
  clue.setup({
    triggers = triggers,
    clues = clues,
    window = { delay = 200, config = { width = "auto" } },
  })
end)
