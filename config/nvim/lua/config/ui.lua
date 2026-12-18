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
  picker = {
    enabled = true,
    hidden = true,
    win = {
      input = { b = { minicompletion_disable = true } },
      preview = { wo = { wrap = true } },
    },
  },
  styles = { win = { border = "rounded" }, lazygit = { border = "rounded" } },
})

require("mini.icons").setup()
MiniIcons.mock_nvim_web_devicons()

local statuscolumn = require("mini.statuscolumn")
statuscolumn.setup({
  content = statuscolumn.gen_content.main({
    { ltype = "virt", lnum = "•" },
    { ltype = "wrap", lnum = "↳" },
  }),
})

require("trouble").setup()
require("mini.misc").safely("later", function()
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
end)
