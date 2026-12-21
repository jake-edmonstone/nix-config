local M = {}
local api, ts = vim.api, vim.treesitter
local ns = api.nvim_create_namespace("picker_syntax")
local labels = api.nvim_create_namespace("picker_labels")
local highlighted = require("config.treesitter")
local max_bytes, max_marks = 16384, 2048

local function language(path)
  local ok, ft = pcall(vim.filetype.match, { filename = path })
  return ok and ft and ts.language.get_lang(ft)
end

local function mark(buf, row, from, to, group)
  if to <= from then return end
  api.nvim_buf_set_extmark(buf, labels, row, from, { end_col = to, hl_group = group, priority = 120 })
end

local function syntax(buf, lang, lines, rows, offset, remaining)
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
          api.nvim_buf_set_extmark(buf, ns, rows[i + 1], offset + left, {
            end_col = offset + right, hl_group = "@" .. capture .. "." .. lang,
            priority = math.max(101, math.min(199, priority + 20)),
          })
        end
      end
    end
  end
  return remaining
end

local function show(buf, items, query)
  MiniPick.default_show(buf, items, query, { show_icons = true })
  api.nvim_buf_clear_namespace(buf, labels, 0, -1)
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  return api.nvim_buf_get_lines(buf, 0, -1, false)
end

local function grep(langs, buf, items, query)
  local lines = show(buf, items, query)
  local remaining, bytes = max_marks, 0
  for i, item in ipairs(items) do
    local line = lines[i]
    local path = item:match("^(.-)%z")
    local number, col, code = line:match("│()%d+()│%d+│()", #(path or "") + 1)
    if path and number then
      mark(buf, i - 1, 0, number - 1, "Comment")
      mark(buf, i - 1, number - 1, col - 1, "Number")
      mark(buf, i - 1, col - 1, code - 1, "Comment")
      -- Compiling a cold C++ highlight query stalls typing for over 100 ms.
      if remaining and #line - code < 300 then
        if langs[path] == nil then langs[path] = language(path) or false end
        local lang = langs[path]
        if highlighted[lang] then
          bytes = bytes + #line - code + 1
          if bytes <= max_bytes then
            local ok, left = pcall(syntax, buf, lang, { line:sub(code) }, { i - 1 }, code - 1, remaining)
            remaining = ok and left
          else
            remaining = nil
          end
        end
      end
    end
  end
  if not remaining then api.nvim_buf_clear_namespace(buf, ns, 0, -1) end
end

function M.grep()
  local langs = {}
  return function(...) grep(langs, ...) end
end

function M.hunks(buf, items, query)
  for i, line in ipairs(show(buf, items, query)) do
    local start, minus, plus, stop, finish = line:match("()│ ()%-%d+,?%d* ()%+%d+,?%d*() │()")
    if minus then
      mark(buf, i - 1, start - 1, minus - 1, "Comment")
      mark(buf, i - 1, minus - 1, plus - 2, "MiniDiffSignDelete")
      mark(buf, i - 1, plus - 1, stop - 1, "MiniDiffSignAdd")
      mark(buf, i - 1, stop - 1, finish - 1, "Comment")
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
  ts.start(buf, "diff")
  if #item.hunk > 500 then return end
  local bytes = 0
  for _, line in ipairs(item.hunk) do
    bytes = bytes + #line
    if #line > 2000 or bytes > max_bytes then return end
  end
  local ok, complete = pcall(highlight_hunk, buf, item)
  if not ok or not complete then api.nvim_buf_clear_namespace(buf, ns, 0, -1) end
end

return M
