local is_dark = vim.g.theme_mode ~= "light"
local colorscheme = is_dark and "dracula" or "catppuccin-latte"
local palette = vim.g.theme

local yellow = palette.yellow
local green = palette.green
local purple = palette.purple
local cyan = palette.cyan
local pink = palette.pink

local status_fg = palette.statuslineForeground or palette.foreground
local mode_fg = palette.statuslineModeForeground or palette.background

local overrides = {
  CursorLine = { bg = palette.cursorLine or palette.currentLineSolid },
  MiniDiffSignAdd = { fg = green },
  MiniDiffSignChange = { fg = cyan },
  MiniDiffSignDelete = { fg = palette.red },
  Added = { link = "MiniDiffSignAdd" },
  Changed = { link = "MiniDiffSignChange" },
  Removed = { link = "MiniDiffSignDelete" },
  NormalFloat = { bg = "NONE", ctermbg = "NONE" },

  TabLineFill = { fg = "NONE" },

  StatusLine = { bg = "NONE" },
  StatusLineTerm = { bg = "NONE" },
  StatusLineTermNC = { bg = "NONE" },
  MiniFilesNormal = { bg = "NONE" },
  MiniFilesBorder = { bg = "NONE" },
  ["@diff.plus.diff"] = { link = "DiffAdd" },
  ["@diff.minus.diff"] = { link = "DiffDelete" },
  TreesitterContextBottom = { underline = true, sp = palette.comment },
}

if is_dark then
  -- Match Delta's diff backgrounds.
  overrides.DiffAdd = { bg = palette.diffAdd, fg = palette.foreground }
  overrides.DiffDelete = { bg = palette.diffDelete, fg = palette.foreground }

  -- Delta-like dark red/green background blocks for mini.diff overlays.
  overrides.MiniDiffOverDelete = { bg = palette.diffDelete }
  overrides.MiniDiffOverChange = { bg = palette.diffDeleteEmphasis }
  overrides.MiniDiffOverContext = { bg = palette.diffDelete }
  overrides.MiniDiffOverAdd = { bg = palette.diffAdd }
  overrides.MiniDiffOverChangeBuf = { bg = palette.diffAddEmphasis }
  overrides.MiniDiffOverContextBuf = { bg = palette.diffAdd }
end

if is_dark then
  require("dracula").setup({ transparent_bg = true, overrides = overrides })
else
  require("catppuccin").setup({
    flavour = "latte",
    transparent_background = true,
    float = { transparent = true },
    highlight_overrides = {
      latte = function() return overrides end,
    },
  })
end
local function apply_highlights()
  vim.api.nvim_set_hl(0, "GitStatusNormal", { fg = palette.foreground })
  vim.api.nvim_set_hl(0, "GitStatusStaged", { fg = green })
  vim.api.nvim_set_hl(0, "GitStatusUnstaged", { fg = palette.red })
  vim.api.nvim_set_hl(0, "GitStatusMixed", { fg = yellow })
  vim.api.nvim_set_hl(0, "GitStatusIgnored", { fg = palette.comment })
  vim.api.nvim_set_hl(0, "PromptFloat", { bg = palette.background })
  vim.api.nvim_set_hl(0, "PromptFloatBorder", { fg = palette.purple, bg = palette.background })
  vim.api.nvim_set_hl(0, "PromptFloatTitle", { fg = palette.background, bg = palette.purple, bold = true })
  vim.api.nvim_set_hl(0, "PromptFloatPlaceholder", { fg = palette.purple, bold = true })
  for _, group in ipairs({ "DiffAdd", "DiffDelete" }) do
    local color = vim.api.nvim_get_hl(0, { name = group, link = false })
    vim.api.nvim_set_hl(0, "Picker" .. group, { bg = color.bg })
  end
  for mode, color in pairs({
    Normal = purple,
    Insert = green,
    Visual = pink,
    Replace = yellow,
    Command = cyan,
    Other = cyan,
  }) do
    vim.api.nvim_set_hl(0, "MiniStatuslineMode" .. mode, { fg = mode_fg, bg = color, bold = true })
    vim.api.nvim_set_hl(0, "StatuslineAccent" .. mode, { fg = color })
  end
  vim.api.nvim_set_hl(0, "StatuslineModified", { fg = yellow, bold = true })
  vim.api.nvim_set_hl(0, "StatuslinePath", { fg = status_fg })
  vim.api.nvim_set_hl(0, "StatuslineFilename", { fg = status_fg, bold = true })
  vim.api.nvim_set_hl(0, "TablineIndicator", { fg = purple })
  vim.api.nvim_set_hl(0, "TablineSeparator", { fg = palette.comment })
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

vim.api.nvim_create_autocmd("ColorScheme", { pattern = colorscheme, callback = apply_highlights })
vim.cmd.colorscheme(colorscheme)
