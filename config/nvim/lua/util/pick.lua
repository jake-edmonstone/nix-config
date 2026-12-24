local M = {}
local api, ts = vim.api, vim.treesitter
local ns = api.nvim_create_namespace("picker_syntax")
local labels = api.nvim_create_namespace("picker_labels")
local highlighted = require("config.treesitter")
-- Parsing and placing extmarks block picker input. Bound both the amount of
-- source text and the number of captures, since even short diffs can be dense.
local max_bytes, max_marks = 16384, 2048

local function language(path)
  local ok, ft = pcall(vim.filetype.match, { filename = path })
  return ok and ft and ts.language.get_lang(ft)
end

local function mark(buf, row, from, to, group)
  if to <= from then return end
  api.nvim_buf_set_extmark(buf, labels, row, from, { end_col = to, hl_group = group, priority = 120 })
end

local function syntax(buf, lang, lines, rows, offset, remaining, spans)
  if #lines == 0 then return remaining end
  local query = ts.query.get(lang, "highlights")
  if not query then return remaining end
  local text = table.concat(lines, "\n")
  local parser = ts.get_string_parser(text, lang)
  local root = parser:parse()[1]:root()
  highlighted[lang] = true
  for id, node, meta in query:iter_captures(root, text) do
    local capture = query.captures[id]
    if capture:sub(1, 1) ~= "_" and capture ~= "spell" and capture ~= "nospell" then
      local first, start, last, stop = node:range()
      local data = meta[id]
      if data then
        local range = ts.get_range(node, text, data)
        first, start, last, stop = range[1], range[2], range[4], range[5]
      end
      -- Keep relative capture priorities between diff and MiniPick matches.
      local priority = tonumber((data and data.priority) or meta.priority) or vim.hl.priorities.treesitter
      for i = first, math.min(last, #lines - 1) do
        local left = i == first and start or 0
        local right = i == last and stop or #lines[i + 1]
        if rows[i + 1] and right > left then
          if remaining == 0 then return nil end
          remaining = remaining - 1
          local opts = {
            end_col = offset + right, hl_group = "@" .. capture .. "." .. lang,
            priority = math.max(101, math.min(199, priority + 20)),
          }
          api.nvim_buf_set_extmark(buf, ns, rows[i + 1], offset + left, opts)
          if spans then spans[#spans + 1] = { left, right, opts } end
        end
      end
    end
  end
  return remaining
end

local function show(buf, items, query, icons)
  MiniPick.default_show(buf, items, query, { show_icons = icons })
  api.nvim_buf_clear_namespace(buf, labels, 0, -1)
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  return api.nvim_buf_get_lines(buf, 0, -1, false)
end

local function snippets(buf, langs, previous, visible)
  local remaining, bytes = max_marks, 0
  return function(key, line, row, code)
    if remaining == 0 or #line - code >= 300 then return end
    if not line:find("%S", code) then return end
    if langs[key] == nil then langs[key] = language(key) or false end
    local lang = langs[key]
    -- Don't load new grammars while filtering. Uncached queries can still
    -- trigger synchronous pattern analysis even with the Nix cache.
    if not highlighted[lang] then return end
    bytes = bytes + #line - code + 1
    if bytes > max_bytes then return end
    local text, offset = line:sub(code), code - 1
    local id = visible and (lang .. "\0" .. text)
    local spans = id and (visible[id] or previous[id])
    if spans then
      if #spans > remaining then
        remaining = 0
        return
      end
      -- The same snippet can move to another row or follow a different prefix.
      for _, span in ipairs(spans) do
        local left, right, opts = unpack(span)
        opts.end_col = offset + right
        api.nvim_buf_set_extmark(buf, ns, row, offset + left, opts)
      end
      remaining = remaining - #spans
      visible[id] = spans
      return
    end
    spans = id and {}
    local ok, left = pcall(syntax, buf, lang, { text }, { row }, offset, remaining, spans)
    if ok and left and spans then visible[id] = spans end
    -- Drop only the incomplete row, not the completed rows above it.
    if not ok or not left then api.nvim_buf_clear_namespace(buf, ns, row, row + 1) end
    remaining = ok and left or 0
  end
end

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
        api.nvim_buf_set_extmark(buf, labels, i - 1, start, { end_col = cut, conceal = "…" })
      end
    end
  end
end

function M.locations(source_buf)
  local langs, cache = {}, {}
  if source_buf then langs[source_buf] = ts.language.get_lang(vim.bo[source_buf].filetype) or false end
  return function(buf, items, query)
    local lines = show(buf, items, query, not source_buf)
    -- Retain only the captures from the last visible screen.
    local previous = cache
    cache = {}
    local highlight = snippets(buf, langs, previous, cache)
    local win = vim.fn.bufwinid(buf)
    local width = win ~= -1 and api.nvim_win_get_width(win) or math.huge
    local starts = {}
    for i, item in ipairs(items) do
      local key, number, col, code = location(item, lines[i], source_buf)
      if key and code then
        if #lines[i] > width then starts[i] = code - 1 end
        mark(buf, i - 1, 0, number - 1, "Comment")
        mark(buf, i - 1, number - 1, col - 1, "Number")
        mark(buf, i - 1, col - 1, code - 1, "Comment")
        highlight(key, lines[i], i - 1, code)
      end
    end
    if next(starts) then reveal(buf, win, width, lines, starts) end
  end
end

local hunk_range = "()│ +()%-%d+,?%d* +()%+%d+,?%d*() +│()"

local function hunk_label(item)
  local _, finish = item.text:find(hunk_range)
  if not finish then return item.text end
  local label = item.text:sub(1, finish) .. " "
  local removed
  for i = 2, #item.hunk do
    local sign, code = item.hunk[i]:match("^([+-])%s*(%S.*)")
    if sign == "+" then return label .. "+ " .. code end
    if sign == "-" and not removed then removed = code end
  end
  return removed and (label .. "- " .. removed) or item.text
end

-- MiniExtra indexes the hunk header, but our rows display the changed code.
-- MiniPick supplies separate string arrays for normal and case-folded searches.
function M.hunk_match()
  local cache = setmetatable({}, { __mode = "k" })
  return function(strings, inds, query)
    if not cache[strings] then
      local fold = vim.o.ignorecase and (not vim.o.smartcase or not table.concat(query):find("%u"))
      cache[strings] = vim.tbl_map(function(item)
        local text = hunk_label(item)
        return fold and vim.fn.tolower(text) or text
      end, MiniPick.get_picker_items())
    end
    return MiniPick.default_match(cache[strings], inds, query)
  end
end

local function diff_background(buf, row, col, sign)
  -- Paint only the background above MiniPickMatchCurrent (201).
  api.nvim_buf_set_extmark(buf, labels, row, col, {
    end_row = row + 1, end_col = 0, hl_eol = true,
    hl_group = sign == "+" and "PickerDiffAdd" or "PickerDiffDelete", priority = 202,
  })
end

function M.hunks(buf, items, query)
  local highlight = snippets(buf, {})
  local entries = vim.tbl_map(function(item)
    return { path = item.path, text = hunk_label(item) }
  end, items)
  for i, line in ipairs(show(buf, entries, query, true)) do
    local start, minus, plus, stop, finish = line:match(hunk_range)
    if minus then
      mark(buf, i - 1, start - 1, minus - 1, "Comment")
      mark(buf, i - 1, minus - 1, plus - 2, "MiniDiffSignDelete")
      mark(buf, i - 1, plus - 1, stop - 1, "MiniDiffSignAdd")
      mark(buf, i - 1, stop - 1, finish - 1, "Comment")
      local sign = line:sub(finish + 1, finish + 1)
      if sign == "+" or sign == "-" then
        diff_background(buf, i - 1, finish, sign)
        highlight(items[i].path, line, i - 1, finish + 3)
      end
    end
  end
end

local function highlight_hunk(buf, item)
  local lang = language(item.path)
  if not lang or not ts.language.add(lang) then return end

  -- Parse each revision separately, keeping context on both sides of the edit.
  local remaining = max_marks
  for _, sign in ipairs({ "-", "+" }) do
    local lines, rows = {}, {}
    for i, line in ipairs(item.hunk) do
      local prefix = line:sub(1, 1)
      if prefix == sign or prefix == " " then
        lines[#lines + 1] = line:sub(2)
        rows[#lines] = (prefix == sign or sign == "+") and (#item.header + i - 1) or false
      end
    end
    remaining = syntax(buf, lang, lines, rows, 1, remaining)
    if not remaining then return end
  end
  return true
end

function M.preview(buf, item)
  api.nvim_buf_clear_namespace(buf, labels, 0, -1)
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  api.nvim_buf_set_lines(buf, 0, -1, false, vim.list_extend(vim.deepcopy(item.header), item.hunk))
  local bytes = 0
  for _, line in ipairs(item.hunk) do
    bytes = bytes + #line
    if #item.hunk > 500 or #line > 2000 or bytes > max_bytes then
      ts.stop(buf)
      return
    end
  end
  ts.start(buf, "diff")
  for i, line in ipairs(item.hunk) do
    local sign = line:sub(1, 1)
    if sign == "+" or sign == "-" then diff_background(buf, #item.header + i - 1, 0, sign) end
  end
  local ok, complete = pcall(highlight_hunk, buf, item)
  if not ok or not complete then api.nvim_buf_clear_namespace(buf, ns, 0, -1) end
end

return M
