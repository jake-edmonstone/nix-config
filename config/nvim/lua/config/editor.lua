local safely = require("mini.misc").safely

-- Reuse existing trees instead of forcing a synchronous parse on bracket motion.
require("matchparen").setup()

safely(
  "later",
  function()
    require("mini.diff").setup({
      mappings = { textobject = "ih" },
      view = { style = "sign", signs = { add = "▎", change = "▎", delete = "" } },
    })
  end
)
safely("later", function() require("mini.git").setup() end)
safely("later", function()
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
safely("later", function()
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
safely("later", function()
  local groups = {}
  for group, words in pairs({
    MiniHipatternsTodo = { "TODO" },
    MiniHipatternsFixme = { "FIX", "FIXME", "BUG", "FIXIT", "ISSUE" },
    MiniHipatternsHack = { "HACK", "WARN", "WARNING", "XXX" },
    MiniHipatternsNote = {
      "NOTE",
      "INFO",
      "PERF",
      "OPTIM",
      "PERFORMANCE",
      "OPTIMIZE",
      "TEST",
      "TESTING",
      "PASSED",
      "FAILED",
    },
  }) do
    for _, word in ipairs(words) do
      groups[word] = group
    end
  end

  require("mini.hipatterns").setup({
    highlighters = {
      todo = {
        pattern = "%f[%w_]()%u+()%s*:",
        group = function(buf, word, data)
          if not groups[word] then return end
          local node = vim.treesitter.get_node({ bufnr = buf, pos = { data.line - 1, data.from_col - 1 } })
          if node and node:type():find("comment") then return groups[word] end
        end,
      },
    },
  })
end)

-- Load optional plugins once; buffer-local mappings live in after/ftplugin.
safely("event:FileType~typst", function()
  vim.cmd.packadd("typst-preview.nvim")
  require("typst-preview").setup({
    open_cmd = "/usr/bin/open -b net.imput.helium %s",
    dependencies_bin = { tinymist = "tinymist", websocat = "websocat" },
  })
end)
safely("event:FileType~markdown", function()
  vim.cmd.packadd("render-markdown.nvim")
  require("render-markdown").setup({
    code = { sign = false, width = "block", right_pad = 1 },
    heading = { sign = false, icons = {} },
    checkbox = { enabled = false },
  })
  require("autolist").setup()
end)
