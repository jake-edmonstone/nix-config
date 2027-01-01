local renderer = require("util.tabline")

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

require("mini.tabline").setup({ format = renderer.format })
vim.o.tabline = "%!v:lua.require'util.tabline'.tabline()"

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
