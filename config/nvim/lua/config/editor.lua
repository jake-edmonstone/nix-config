local later = require("mini.misc").safely

later("later", function()
  require("mini.diff").setup({
    mappings = { textobject = "ih" },
    view = { style = "sign", signs = { add = "▎", change = "▎", delete = "" } },
  })
end)
later("later", function() require("mini.git").setup() end)
later("later", function()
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
end)
later("later", function()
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
end)
-- Typst can install and undo buffer pairs during :restart before deferred setup.
require("mini.pairs").setup()
later("later", function() require("todo-comments").setup() end)

-- Load optional plugins once; buffer-local mappings live in after/ftplugin.
vim.api.nvim_create_autocmd("FileType", {
  pattern = "typst",
  once = true,
  callback = function()
    vim.cmd.packadd("typst-preview.nvim")
    require("typst-preview").setup({
      open_cmd = "open -b net.imput.helium %s",
      dependencies_bin = { tinymist = "tinymist", websocat = "websocat" },
    })
  end,
})
vim.api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  once = true,
  callback = function()
    vim.cmd.packadd("render-markdown.nvim")
    require("render-markdown").setup({
      code = { sign = false, width = "block", right_pad = 1 },
      heading = { sign = false, icons = {} },
      checkbox = { enabled = false },
    })
    require("autolist").setup()
  end,
})
