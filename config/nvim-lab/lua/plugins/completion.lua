return {
  {
    "saghen/blink.cmp",
    opts = {
      cmdline = { enabled = false },
      sources = {
        default = {
          "lsp",
          "path",
          "snippets",
          "buffer",
        },
        per_filetype = {
          prompt = { "prompt_ctx" },
        },
        providers = {
          prompt_ctx = {
            module = "util.prompt.blink-source",
            name = "Prompt",
          },
        },
      },
      completion = {
        menu = { border = "none" },
        list = {
          selection = {
            preselect = false,
            auto_insert = false,
          },
        },
        ghost_text = { enabled = false },
      },
      keymap = {
        preset = "enter",
        ["<Tab>"] = {
          function(cmp)
            return cmp.accept({ index = 1 })
          end,
          "fallback",
        },
        ["<S-Tab>"] = {
          "fallback",
        },
        ["<C-l>"] = { "snippet_forward", "fallback" },
        ["<C-h>"] = { "snippet_backward", "fallback" },
      },
    },
  },
}
