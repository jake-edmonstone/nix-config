local api = vim.api

local function placement(top, bottom, rows, lines)
  local above, below = top - 1, rows - bottom
  local room = math.max(above, below) - 3 -- border and one row gap
  local limit = math.max(1, math.floor(lines * 0.4))
  local anchor, row = "NW", bottom + 1
  if room < 1 then
    row = math.floor((rows - 3) / 2)
  elseif above > below then
    anchor, row = "SW", top - 1
  end
  if room > 0 then limit = math.min(limit, room) end
  return anchor, row, limit, room < 1
end

return function(default, first, last)
  local source_win = api.nvim_get_current_win()
  local cursor = vim.fn.screenpos(source_win, vim.fn.line("."), vim.fn.col(".")).row
  local top, bottom = cursor, cursor
  if first then
    local start = vim.fn.screenpos(source_win, first, 1).row
    local finish = vim.fn.screenpos(source_win, last, vim.fn.col({ last, "$" })).row
    if start > 0 then top = start end
    if finish > 0 then bottom = finish end
  end

  local rows = vim.o.lines - vim.o.cmdheight
  local anchor, row, limit, centered = placement(top, bottom, rows, vim.o.lines)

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

  local function resize()
    if not api.nvim_win_is_valid(win) then return end
    local h = api.nvim_win_text_height(win, { max_height = limit + 1 }).all
    -- A caret after the final cell needs a row of its own.
    if h <= limit and api.nvim_get_current_win() == win and vim.fn.mode():match("^[iR]") then
      local line, len = vim.fn.line("."), #api.nvim_get_current_line()
      if len > 0 and vim.fn.screenpos(win, line, len + 1).row > vim.fn.screenpos(win, line, len).row then h = h + 1 end
    end
    local height = math.min(h, limit)
    if api.nvim_win_get_height(win) ~= height then
      if centered then
        local center = math.floor((rows - height - 2) / 2)
        api.nvim_win_set_config(win, { relative = "editor", row = center, col = col, height = height })
      else
        api.nvim_win_set_height(win, height)
      end
    end
    -- Growing a wrapped window can leave its first screen rows scrolled away.
    if h <= limit then api.nvim_win_call(win, function() vim.fn.winrestview({ topline = 1, skipcol = 0 }) end) end
  end

  if default then
    api.nvim_buf_set_lines(buf, 0, -1, false, { default })
    api.nvim_win_set_cursor(win, { 1, #default })
  end
  resize()
  api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "TextChangedP" }, {
    buffer = buf,
    callback = resize,
  })

  vim.schedule(resize)
  return buf, win
end
