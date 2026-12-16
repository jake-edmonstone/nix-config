local tabs = require("mini.tabline")
local icons = {}

vim.api.nvim_create_autocmd("DiagnosticChanged", {
  callback = function(ev)
    local counts = vim.diagnostic.count(ev.buf)
    local errors, warnings = counts[vim.diagnostic.severity.ERROR], counts[vim.diagnostic.severity.WARN]
    local badges = (errors and "  " .. errors or "") .. (warnings and "  " .. warnings or "")
    if vim.b[ev.buf].lab_badges ~= badges then
      vim.b[ev.buf].lab_badges = badges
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
    local badges = vim.b[buf].lab_badges
    if badges and badges ~= "" and vim.diagnostic.is_enabled({ bufnr = buf }) then
      label = label .. badges
    end
    return marker .. " " .. icon .. " " .. label .. (modified and " " or "   ")
  end,
})

-- Mini escapes labels, so add highlights after it truncates the tabs.
local M = {}
function M.tabline()
  icons = {}
  local line = tabs.make_tabline_string()
  local prefix = "(%%#MiniTabline%a+#)(%%(%d+)@MiniTablineSwitchBuffer@)([^%% ]+) ([^%% ]+) "
  line = line:gsub(prefix, function(style, click, id, marker, icon)
    local tab = icons[tonumber(id)]
    if marker ~= tab.marker or icon ~= tab.icon then return nil end
    local indicator = marker == "▎" and "%#LabIndicator#" or "%#LabSeparator#"
    return click .. indicator .. marker .. style .. " %#" .. tab.hl .. "#" .. icon .. style .. " "
  end)
  if not line:find("", 1, true) and not line:find("", 1, true) then return line end
  return (line:gsub("(%%#MiniTabline%a+#)([^%%]*)", function(style, label)
    return style .. label:gsub(" (%S+) (%d+)", function(icon, count)
      local hl = icon == "" and "DiagnosticError" or icon == "" and "DiagnosticWarn"
      if hl then return " %#" .. hl .. "#" .. icon .. " " .. count .. style end
    end)
  end))
end
vim.o.tabline = "%!v:lua.require'plugins.bars'.tabline()"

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
  if vim.o.showtabline ~= show then
    vim.o.showtabline = show
  end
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

-- Cache names outside the redraw path.
vim.api.nvim_create_autocmd({ "LspAttach", "LspDetach" }, {
  callback = function(ev)
    local names = {}
    for _, client in ipairs(vim.lsp.get_clients({ bufnr = ev.buf })) do
      if ev.event == "LspAttach" or client.id ~= ev.data.client_id then
        names[#names + 1] = client.name
      end
    end
    vim.b[ev.buf].lab_servers = #names > 0 and "󰒋 " .. table.concat(names, ", ") or nil
  end,
})

local sl = require("mini.statusline")
local count_hl = {
  ["+"] = "MiniDiffSignAdd",
  ["~"] = "MiniDiffSignChange",
  ["-"] = "MiniDiffSignDelete",
}

local function color_counts(section)
  return (section:gsub("([+~%-])(%d+)", function(sign, count)
    return "%#" .. count_hl[sign] .. "#" .. sign .. count .. "%#LabPath#"
  end))
end

sl.setup({
  content = {
    active = function()
      local mode, hl = sl.section_mode({ trunc_width = 80 })
      local accent = hl:gsub("MiniStatuslineMode", "LabAccent")
      local diff = sl.section_diff({ trunc_width = 75 })
      local dir = vim.fn.bufname():match("^.*/") or ""
      local path = dir:gsub("%%", "%%%%") .. (vim.bo.modified and "%#LabModified#%t ●" or "%#LabFilename#%t")
      local branch = (vim.b.minigit_summary or {}).head_name
      local git = branch and branch ~= "" and not sl.is_truncated(75) and " " .. branch:gsub("%%", "%%%%") or ""
      local icon, icon_hl = MiniIcons.get("filetype", vim.bo.filetype)
      return sl.combine_groups({
        { hl = hl, strings = { mode:upper() } },
        { hl = accent, strings = { git } },
        { hl = icon_hl, strings = { icon } },
        "%<",
        { hl = "LabPath", strings = { path } },
        "%=",
        { hl = "LabPath", strings = { color_counts(diff) } },
        { hl = "LabPath", strings = { not sl.is_truncated(80) and vim.b.lab_servers or "" } },
        { hl = accent, strings = { "%p%%  %l:%c" } },
      })
    end,
  },
})
return M
