-- Align wrapped text after list markers and optional task checkboxes.
vim.opt_local.breakindent = true
vim.opt_local.breakindentopt = "list:-1"
vim.bo.formatlistpat = [[^\s*\%([-*+]\|\d\+[.)]\)\s\+\%(\[[ xX]\]\s\+\)\?\|]] .. vim.bo.formatlistpat
vim.b.undo_ftplugin = (vim.b.undo_ftplugin and vim.b.undo_ftplugin .. " | " or "")
  .. "setlocal breakindent< breakindentopt< formatlistpat<"

local function map(mode, lhs, rhs, desc)
  vim.keymap.set(mode, lhs, rhs, { buffer = true, desc = desc, expr = type(rhs) == "function" })
  local undo = ("execute '%sunmap <buffer> %s'"):format(mode, lhs)
  vim.b.undo_ftplugin = (vim.b.undo_ftplugin and vim.b.undo_ftplugin .. " | " or "") .. undo
end

map("n", "o", "o<cmd>AutolistNewBullet<cr>", "Continue list below")
map("n", "O", "O<cmd>AutolistNewBulletBefore<cr>", "Continue list above")
map("n", "<CR>", "<cmd>AutolistToggleCheckbox<cr><CR>", "Toggle checkbox")
map("i", "<Tab>", function()
  if vim.fn.pumvisible() == 0 then return "<cmd>AutolistTab<cr>" end
  return vim.fn.complete_info({ "selected" }).selected == -1 and "<C-n><C-y>" or "<C-y>"
end, "Accept completion or indent list item")
map("i", "<S-Tab>", "<cmd>AutolistShiftTab<cr>", "Dedent list item")
map("i", "<CR>", "<CR><cmd>AutolistNewBullet<cr>", "Continue list")
