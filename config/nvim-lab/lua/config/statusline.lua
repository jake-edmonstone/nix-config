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
-- which-key waits for input on visual entry (folke/which-key.nvim#1077).
vim.api.nvim_create_autocmd("ModeChanged", {
  pattern = { "*:V", "*:\22" },
  callback = vim.schedule_wrap(function()
    vim.cmd.redrawstatus()
  end),
})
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
        { hl = "LabPath", strings = { sl.section_diagnostics({ trunc_width = 75 }) } },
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
