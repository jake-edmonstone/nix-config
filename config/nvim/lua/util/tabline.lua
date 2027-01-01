local tabs = require("mini.tabline")
local icons = {}
local M = {}

function M.format(buf, label)
  local marker = buf == vim.api.nvim_get_current_buf() and "▎" or "▏"
  local icon, hl = MiniIcons.get("file", vim.api.nvim_buf_get_name(buf))
  icons[buf] = { marker = marker, icon = icon, hl = hl }
  local modified = vim.bo[buf].modified
  if modified then label = label .. " ●" end
  local badges = vim.b[buf].tabline_badges
  if badges and badges ~= "" and vim.diagnostic.is_enabled({ bufnr = buf }) then label = label .. badges end
  return marker .. " " .. icon .. " " .. label .. (modified and " " or "   ")
end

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

function M.tabline()
  icons = {}
  return decorate(tabs.make_tabline_string(), icons)
end

return M
