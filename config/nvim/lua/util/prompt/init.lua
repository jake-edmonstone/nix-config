local M = {}
local api = vim.api
local context = require("util.prompt.context")

local placeholder_pattern = [[\C[0-9A-Za-z_]\@<!\%(]] .. table.concat(context.names, [[\|]]) .. [[\)[0-9A-Za-z_]\@!]]

--- Open a floating prompt window with wrapping support.
---@param default? string Text to prefill
function M.ask(default)
  local source_win = api.nvim_get_current_win()
  local source_buf = api.nvim_get_current_buf()

  local first, last
  if default and default:find("@selection", 1, true) then
    first, last = context.selection_lines()
  end
  local buf, win = require("util.prompt.window")(default, first, last)
  vim.b[buf].minicompletion_disable = true
  vim.bo[buf].filetype = "prompt"
  -- Native completion can emit TextChangedI again after the menu closes.
  local completed_tick
  api.nvim_create_autocmd("CompleteDone", {
    buffer = buf,
    callback = function() completed_tick = api.nvim_buf_get_changedtick(buf) end,
  })
  api.nvim_create_autocmd("TextChangedI", {
    buffer = buf,
    callback = function()
      if completed_tick == api.nvim_buf_get_changedtick(buf) then return end
      local prefix = context.prefix(api.nvim_get_current_line():sub(1, vim.fn.col(".") - 1))
      if not prefix then return end
      local items = vim.tbl_filter(function(name) return vim.startswith(name, prefix) end, context.names)
      if #items > 0 then vim.fn.complete(vim.fn.col(".") - #prefix, items) end
    end,
  })

  vim.fn.matchadd("PromptFloatPlaceholder", placeholder_pattern, 10, -1, { window = win })

  local function close()
    vim.cmd.stopinsert()
    api.nvim_win_close(win, true)
  end

  vim.cmd.startinsert({ bang = true })

  local function submit()
    if not api.nvim_win_is_valid(win) then return end
    local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
    local text = table.concat(lines, "\n")
    close()
    if not text:find("%S") then return end
    local result = context.inject(text, source_win, source_buf)
    if not result then return end
    vim.fn.setreg("+", result)
    vim.notify("Prompt copied to clipboard", vim.log.levels.INFO)
  end

  local kopts = { buf = buf, silent = true }
  vim.keymap.set("i", "<CR>", function()
    if vim.fn.pumvisible() == 1 and vim.fn.complete_info({ "selected" }).selected >= 0 then return "<C-y>" end
    vim.schedule(submit)
    return ""
  end, { buf = buf, expr = true })
  vim.keymap.set("n", "<CR>", submit, kopts)
  vim.keymap.set("n", "q", close, kopts)
  vim.keymap.set("n", "<Esc>", close, kopts)
end

return M
