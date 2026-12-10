return {
  { "folke/flash.nvim", enabled = false },

  {
    "nvim-treesitter/nvim-treesitter-context",
    opts = { max_lines = 0 }, -- No context-height limit.
  },

  {
    "nvim-mini/mini.ai",
    opts = {
      mappings = {
        around_next = "", -- free an for builtin treesitter node selection
        inside_next = "", -- free in for builtin treesitter node selection
      },
    },
  },

  {
    "folke/noice.nvim",
    opts = { presets = { lsp_doc_border = true } },
  },

  {
    "folke/snacks.nvim",
    init = function()
      -- TODO: remove once Snacks recognizes Rex's Kitty graphics and placeholders.
      -- Use the documented detection override; see TECH_DEBT.md.
      if vim.env.TERM_PROGRAM == "rex" then
        vim.env.SNACKS_GHOSTTY = "true"
      end
    end,
    opts = {
      dashboard = { enabled = false },
      explorer = { enabled = false },
      -- Inline image rendering (PDF / LaTeX / Mermaid / raster) via Kitty
      -- graphics. `needs_setup = true` in Snacks.image, so this opt-in is
      -- required. Render dependencies are managed by Nix; magick and gs remain
      -- global CLIs, while tectonic and mmdc are on Neovim's wrapper PATH.
      image = { enabled = true },
      styles = {
        win = { border = "rounded" },
        news = { border = "rounded" },
        lazygit = { border = "rounded" },
      },
      picker = {
        win = { preview = { wo = { wrap = true } } },
        sources = {
          files = { hidden = true },
          explorer = { layout = { layout = { position = "right" } } },
        },
        layout = { preset = "default" },
        hidden = true,
      },
    },
  },

  {
    "pwntester/octo.nvim",
    opts = { use_local_fs = true },
  },

  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      opts.options.component_separators = { left = "", right = "" } -- pipe separator character: │
      opts.options.section_separators = ""
      local pretty_path = LazyVim.lualine.pretty_path({ modified_sign = " ●", modified_hl = "LualineModified" })
      opts.sections.lualine_c = {
        { "diagnostics" },
        { "filetype", icon_only = true, separator = "", padding = { left = 1, right = 0 } },
        {
          function()
            local footer = vim.b.startup_footer
            if footer and footer.tick == vim.api.nvim_buf_get_changedtick(0) and vim.api.nvim_buf_get_name(0) == "" then
              return footer.text
            end
            return pretty_path()
          end,
        },
      }
      table.insert(opts.sections.lualine_x, { "lsp_status" })
      opts.sections.lualine_z = {}
    end,
  },

  {
    "nvim-mini/mini.diff",
    event = "LazyFile",
    opts = {
      mappings = {
        apply = "",
        reset = "",
        textobject = "",
        goto_first = "",
        goto_prev = "",
        goto_next = "",
        goto_last = "",
      },
      view = {
        style = "sign",
        -- Keep mini.diff active for overlay only; let gitsigns own gutter visuals.
        signs = { add = " ", change = " ", delete = " " },
        priority = 1,
      },
    },
    keys = {
      {
        "<leader>go",
        function()
          require("mini.diff").toggle_overlay(0)
        end,
        desc = "Toggle mini.diff overlay",
      },
    },
  },
}
