local is_dark = vim.g.theme_mode ~= "light"
local colorscheme = is_dark and "dracula" or "catppuccin-latte"
local palette = vim.g.theme

local yellow = palette.yellow
local green = palette.green
local purple = palette.purple
local cyan = palette.cyan
local pink = palette.pink

local white = is_dark and "#ABB2BF" or palette.foreground
local black = is_dark and "#191A21" or palette.background

local overrides = {
  CursorLine = { bg = is_dark and "#2E303E" or palette.currentLineSolid },
  NormalFloat = { bg = "NONE", ctermbg = "NONE" },

  TabLineFill = { fg = "NONE" },

  StatusLine = { bg = "NONE" },
  StatusLineTerm = { bg = "NONE" },
  StatusLineTermNC = { bg = "NONE" },
  MiniFilesNormal = { bg = "NONE" },
  MiniFilesBorder = { bg = "NONE" },
  TreesitterContextBottom = { underline = true, sp = palette.comment },

  SnacksDiffAddLineNr = { fg = palette.green, bg = "NONE" },
  SnacksDiffDeleteLineNr = { fg = palette.red, bg = "NONE" },
  SnacksDiffContextLineNr = { fg = palette.comment, bg = "NONE" },
}

if is_dark then
  overrides.MiniDiffSignAdd = { link = "GitSignsAdd" }
  overrides.MiniDiffSignChange = { link = "GitSignsChange" }
  overrides.MiniDiffSignDelete = { link = "GitSignsDelete" }

  -- Match Delta's `plus-style` and `minus-style` for diff lines. Snacks
  -- overlays syntax colors on code, so the background carries the add/remove cue.
  overrides.DiffAdd = { bg = "#002800", fg = "#F8F8F2" }
  overrides.DiffDelete = { bg = "#3f0001", fg = "#F8F8F2" }

  -- Delta-like dark red/green background blocks for mini.diff overlays.
  overrides.MiniDiffOverDelete = { bg = "#3f0001" }
  overrides.MiniDiffOverChange = { bg = "#901011" }
  overrides.MiniDiffOverContext = { bg = "#3f0001" }
  overrides.MiniDiffOverAdd = { bg = "#002800" }
  overrides.MiniDiffOverChangeBuf = { bg = "#006000" }
  overrides.MiniDiffOverContextBuf = { bg = "#002800" }
end

if is_dark then
  require("dracula").setup({ transparent_bg = true, overrides = overrides })
else
  require("catppuccin").setup({
    flavour = "latte",
    transparent_background = true,
    float = { transparent = true },
    highlight_overrides = {
      latte = function()
        return overrides
      end,
    },
  })
end
local function apply_bar_highlights()
  for mode, color in pairs({
    Normal = purple,
    Insert = green,
    Visual = pink,
    Replace = yellow,
    Command = cyan,
    Other = cyan,
  }) do
    vim.api.nvim_set_hl(0, "MiniStatuslineMode" .. mode, { fg = black, bg = color, bold = true })
    vim.api.nvim_set_hl(0, "LabAccent" .. mode, { fg = color })
  end
  vim.api.nvim_set_hl(0, "LabModified", { fg = yellow, bold = true })
  vim.api.nvim_set_hl(0, "LabPath", { fg = white })
  vim.api.nvim_set_hl(0, "LabFilename", { fg = white, bold = true })
  vim.api.nvim_set_hl(0, "LabIndicator", { fg = purple })
  vim.api.nvim_set_hl(0, "LabSeparator", { fg = palette.comment })
  for _, state in ipairs({ "Current", "Visible", "Hidden" }) do
    local selected = state == "Current"
    vim.api.nvim_set_hl(0, "MiniTabline" .. state, {
      fg = selected and palette.foreground or palette.comment,
      bold = selected,
      italic = selected,
    })
    vim.api.nvim_set_hl(0, "MiniTablineModified" .. state, {
      fg = yellow,
      bold = selected,
      italic = selected,
    })
  end
  vim.api.nvim_set_hl(0, "MiniTablineFill", { bg = "NONE" })
end

vim.api.nvim_create_autocmd("ColorScheme", { pattern = colorscheme, callback = apply_bar_highlights })
vim.cmd.colorscheme(colorscheme)
