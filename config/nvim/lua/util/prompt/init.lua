local M = {}
local api = vim.api
local context = require("util.prompt.context")


local placeholder_pattern = [[\C[0-9A-Za-z_]\@<!\%(]] .. table.concat(context.names, [[\|]]) .. [[\)[0-9A-Za-z_]\@!]]

local palette = vim.g.theme
api.nvim_set_hl(0, "PromptFloat", { bg = palette.background })
api.nvim_set_hl(0, "PromptFloatBorder", { fg = palette.purple, bg = palette.background })
api.nvim_set_hl(0, "PromptFloatTitle", { fg = palette.background, bg = palette.purple, bold = true })
api.nvim_set_hl(0, "PromptFloatPlaceholder", { fg = palette.purple, bold = true })

--- Open a floating prompt window with wrapping support.
---@param default? string Text to prefill
function M.ask(default)
  local source_win = api.nvim_get_current_win()
  local source_buf = api.nvim_get_current_buf()

  local cursor = vim.fn.screenpos(source_win, vim.fn.line("."), vim.fn.col(".")).row
  local top, bottom = cursor, cursor
  if default and default:find("@selection", 1, true) then
    local first, last = context.selection_lines()
    if first then
      local start = vim.fn.screenpos(source_win, first, 1).row
      local finish = vim.fn.screenpos(source_win, last, vim.fn.col({ last, "$" })).row
      if start > 0 then top = start end
      if finish > 0 then bottom = finish end
    end
  end

  local rows = vim.o.lines - vim.o.cmdheight
  local above, below = top - 1, rows - bottom
  local room = math.max(above, below) - 3 -- border and one row gap
  local limit = math.max(1, math.floor(vim.o.lines * 0.4))
  local anchor, row = "NW", bottom + 1
  if room < 1 then
    row = math.floor((rows - 3) / 2)
  elseif above > below then
    anchor, row = "SW", top - 1
  end
  if room > 0 then limit = math.min(limit, room) end

  local buf = api.nvim_create_buf(false, true)
  local width = math.max(1, math.floor(vim.o.columns / 2))
  local col = math.floor((vim.o.columns - width) / 2)
  local win = api.nvim_open_win(buf, true, {
    relative = "editor",
    style = "minimal",
    anchor = anchor,
    row = row,
    col = col,
    width = width,
    height = 1,
    border = "rounded",
    title = " 󰭻 Prompt ",
    title_pos = "center",
  })

  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  vim.wo[win].scrolloff = 0
  vim.wo[win].winhl = "Normal:PromptFloat,FloatBorder:PromptFloatBorder,FloatTitle:PromptFloatTitle"
  vim.bo[buf].bufhidden = "wipe"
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

  if default then
    api.nvim_buf_set_lines(buf, 0, -1, false, { default })
    api.nvim_win_set_cursor(win, { 1, #default })
  end

  local function resize()
    if not api.nvim_win_is_valid(win) then return end
    local h = api.nvim_win_text_height(win, { max_height = limit + 1 }).all
    -- A caret after the final cell needs a row of its own.
    if h <= limit and api.nvim_get_current_win() == win and vim.fn.mode():match("^[iR]") then
      local line, len = vim.fn.line("."), #api.nvim_get_current_line()
      if len > 0 and vim.fn.screenpos(win, line, len + 1).row > vim.fn.screenpos(win, line, len).row then
        h = h + 1
      end
    end
    local height = math.min(h, limit)
    if api.nvim_win_get_height(win) ~= height then
      if room < 1 then
        local center = math.floor((rows - height - 2) / 2)
        api.nvim_win_set_config(win, { relative = "editor", row = center, col = col, height = height })
      else
        api.nvim_win_set_height(win, height)
      end
    end
    -- Growing a wrapped window can leave its first screen rows scrolled away.
    if h <= limit then
      api.nvim_win_call(win, function() vim.fn.winrestview({ topline = 1, skipcol = 0 }) end)
    end
  end

  vim.fn.matchadd("PromptFloatPlaceholder", placeholder_pattern, 10, -1, { window = win })
  resize()

  local function close()
    vim.cmd.stopinsert()
    api.nvim_win_close(win, true)
  end

  api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "TextChangedP" }, {
    buffer = buf,
    callback = resize,
  })

  vim.cmd.startinsert({ bang = true })
  vim.schedule(resize)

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
    if vim.fn.pumvisible() == 1 and vim.fn.complete_info({ "selected" }).selected >= 0 then
      return "<C-y>"
    end
    vim.schedule(submit)
    return ""
  end, { buf = buf, expr = true })
  vim.keymap.set("n", "<CR>", submit, kopts)
  vim.keymap.set("n", "q", close, kopts)
  vim.keymap.set("n", "<Esc>", close, kopts)
end

return M
