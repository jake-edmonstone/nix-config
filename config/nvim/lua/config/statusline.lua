-- Cache names outside the redraw path.
vim.api.nvim_create_autocmd({ "LspAttach", "LspDetach" }, {
  group = vim.api.nvim_create_augroup("LspStatusline", { clear = true }),
  callback = function(ev)
    local names = {}
    for _, client in ipairs(require("util.lsp_clients")(ev)) do
      names[#names + 1] = client.name
    end
    vim.b[ev.buf].statusline_servers = #names > 0 and "󰒋 " .. table.concat(names, ", ") or nil
  end,
})

local sl = require("mini.statusline")
local count_hl = {
  ["+"] = "MiniDiffSignAdd",
  ["~"] = "MiniDiffSignChange",
  ["-"] = "MiniDiffSignDelete",
}

local function color_counts(section)
  return (
    section:gsub(
      "([+~%-])(%d+)",
      function(sign, count) return "%#" .. count_hl[sign] .. "#" .. sign .. count .. "%#StatuslinePath#" end
    )
  )
end

sl.setup({
  content = {
    active = function()
      local mode, hl = sl.section_mode({ trunc_width = 80 })
      local accent = hl:gsub("MiniStatuslineMode", "StatuslineAccent")
      local diff = sl.section_diff({ trunc_width = 75 })
      local dir = vim.fn.bufname():match("^.*/") or ""
      local path = dir:gsub("%%", "%%%%")
        .. (vim.bo.modified and "%#StatuslineModified#%t ●" or "%#StatuslineFilename#%t")
      local branch = (vim.b.minigit_summary or {}).head_name
      local git = branch and branch ~= "" and not sl.is_truncated(75) and " " .. branch:gsub("%%", "%%%%") or ""
      local icon, icon_hl = MiniIcons.get("filetype", vim.bo.filetype)
      return sl.combine_groups({
        { hl = hl, strings = { mode:upper() } },
        { hl = accent, strings = { git } },
        { hl = "StatuslinePath", strings = { sl.section_diagnostics({ trunc_width = 75 }) } },
        { hl = icon_hl, strings = { icon } },
        "%<",
        { hl = "StatuslinePath", strings = { path } },
        "%=",
        { hl = "StatuslinePath", strings = { color_counts(diff) } },
        { hl = "StatuslinePath", strings = { not sl.is_truncated(80) and vim.b.statusline_servers or "" } },
        { hl = accent, strings = { "%p%%  %l:%c" } },
      })
    end,
  },
})
