local api, ts = vim.api, vim.treesitter
local render = require("util.pick.render")
local hunks = require("util.pick.hunks")
local M = { hunks = hunks.hunks, hunk_match = hunks.hunk_match, preview = hunks.preview }

-- Read byte offsets after MiniPick expands tabs and prepends icons.
local function location(item, line, source_buf)
  if source_buf then return source_buf, line:match("^ *()%d+()│()") end
  if type(item) == "table" then
    -- MiniExtra's byte offset excludes the icon and includes the displayed path.
    if not (item.text_start_col and item.lnum and item.col) then return end
    local prefix = ("│%d│%d│ "):format(item.lnum, item.col)
    local start = item.text_start_col - #prefix + 1
    return item.path, line:match("│()%d+()│%d+│ ()", start)
  end
  local path = item:match("^(.-)%z")
  return path, line:match("│()%d+()│%d+│()", #(path or "") + 1)
end

-- Shorten only the display: MiniPick's matches and syntax use original byte offsets.
local function reveal(buf, win, width, lines, starts)
  local ranges = api.nvim_get_namespaces().MiniPickRanges
  if not ranges then return end
  width = width - 1 -- reserve the extends marker
  local matches = {}
  for _, m in ipairs(api.nvim_buf_get_extmarks(buf, ranges, 0, -1, { details = true })) do
    local i, col = m[2] + 1, m[3]
    if starts[i] and col >= starts[i] then
      matches[i] = matches[i] or { first = col }
      matches[i].last = m[4].end_col
    end
  end
  for i, match in pairs(matches) do
    local line, start = lines[i], starts[i]
    -- MiniPick already expanded tabs, so widths don't depend on the starting column.
    if match.last and api.nvim_strwidth(line:sub(1, match.last)) > width then
      local room = width - api.nvim_strwidth(line:sub(1, start)) - 1
      local span = api.nvim_strwidth(line:sub(match.first + 1, match.last))
      -- Keep a little context, allowing two cells per character. Never split UTF-8.
      local context = math.max(0, math.min(12, math.floor((room - span) / 2)))
      local first = vim.str_utfindex(line, "utf-32", match.first)
      local cut = vim.str_byteindex(line, "utf-32", math.max(0, first - context))
      if cut > start and room > 0 then
        vim.wo[win][0].conceallevel = 2
        vim.wo[win][0].concealcursor = "nvic"
        api.nvim_buf_set_extmark(buf, render.labels, i - 1, start, { end_col = cut, conceal = "…" })
      end
    end
  end
end

function M.locations(source_buf)
  local langs, cache = {}, {}
  if source_buf then langs[source_buf] = ts.language.get_lang(vim.bo[source_buf].filetype) or false end
  return function(buf, items, query)
    local lines = render.show(buf, items, query, not source_buf)
    -- Retain only the captures from the last visible screen.
    local previous = cache
    cache = {}
    local highlight = render.snippets(buf, langs, previous, cache)
    local win = vim.fn.bufwinid(buf)
    local width = win ~= -1 and api.nvim_win_get_width(win) or math.huge
    local starts = {}
    for i, item in ipairs(items) do
      local key, number, col, code = location(item, lines[i], source_buf)
      if key and code then
        if #lines[i] > width then starts[i] = code - 1 end
        render.mark(buf, i - 1, 0, number - 1, "Comment")
        render.mark(buf, i - 1, number - 1, col - 1, "Number")
        render.mark(buf, i - 1, col - 1, code - 1, "Comment")
        highlight(key, lines[i], i - 1, code)
      end
    end
    if next(starts) then reveal(buf, win, width, lines, starts) end
  end
end

return M
