local tabs = require("mini.tabline")
local icons = {}

vim.api.nvim_create_autocmd("DiagnosticChanged", {
  callback = function(ev)
    local counts = vim.diagnostic.count(ev.buf)
    local errors, warnings = counts[vim.diagnostic.severity.ERROR], counts[vim.diagnostic.severity.WARN]
    local badges = (errors and "  " .. errors or "") .. (warnings and "  " .. warnings or "")
    if vim.b[ev.buf].tabline_badges ~= badges then
      vim.b[ev.buf].tabline_badges = badges
      vim.cmd.redrawtabline()
    end
  end,
})

tabs.setup({
  format = function(buf, label)
    local marker = buf == vim.api.nvim_get_current_buf() and "▎" or "▏"
    local icon, hl = MiniIcons.get("file", vim.api.nvim_buf_get_name(buf))
    icons[buf] = { marker = marker, icon = icon, hl = hl }
    local modified = vim.bo[buf].modified
    if modified then label = label .. " ●" end
    local badges = vim.b[buf].tabline_badges
    if badges and badges ~= "" and vim.diagnostic.is_enabled({ bufnr = buf }) then label = label .. badges end
    return marker .. " " .. icon .. " " .. label .. (modified and " " or "   ")
  end,
})

-- Mini escapes labels, so add highlights after it truncates the tabs.
local function decorate(line, tabs_by_id)
  local prefix = "(%%#MiniTabline%a+#)(%%(%d+)@MiniTablineSwitchBuffer@)([^%% ]+) ([^%% ]+) "
  line = line:gsub(prefix, function(style, click, id, marker, icon)
    local tab = tabs_by_id[tonumber(id)]
    if not tab or marker ~= tab.marker or icon ~= tab.icon then return nil end
    local indicator = marker == "▎" and "%#TablineIndicator#" or "%#TablineSeparator#"
    return click .. indicator .. marker .. style .. " %#" .. tab.hl .. "#" .. icon .. style .. " "
  end)
  if not line:find("", 1, true) and not line:find("", 1, true) then return line end
  -- Shield literal %% from the format parser. Filenames cannot contain NUL.
  line = line:gsub("%%%%", "\0")
  line = line:gsub("(%%#MiniTabline%a+#)([^%%]*)", function(style, label)
    return style
      .. label:gsub(" (%S+) (%d+)", function(icon, count)
        local hl = icon == "" and "DiagnosticError" or icon == "" and "DiagnosticWarn"
        if hl then return " %#" .. hl .. "#" .. icon .. " " .. count .. style end
      end)
  end)
  return (line:gsub("%z", "%%%%"))
end
local M = {}
function M.tabline()
  icons = {}
  return decorate(tabs.make_tabline_string(), icons)
end
vim.o.tabline = "%!v:lua.require'config.tabline'.tabline()"

-- A session restore can add many buffers in one turn. Scan the list once.
local pending = false
local function visibility()
  pending = false
  local show = 1
  local seen = false
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted then
      if seen then
        show = 2
        break
      end
      seen = true
    end
  end
  if vim.o.showtabline ~= show then vim.o.showtabline = show end
end
vim.api.nvim_create_autocmd({ "BufAdd", "BufDelete" }, {
  callback = function()
    if not pending then
      pending = true
      vim.schedule(visibility)
    end
  end,
})
visibility()

return M
