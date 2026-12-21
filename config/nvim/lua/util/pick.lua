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

local function snippets(buf, langs)
  local remaining, bytes = max_marks, 0
  return function(path, line, row, code)
    if not remaining or #line - code >= 300 then return end
    if langs[path] == nil then langs[path] = language(path) or false end
    local lang = langs[path]
    -- Compiling a cold C++ highlight query stalls typing for over 100 ms.
    if not highlighted[lang] then return end
    bytes = bytes + #line - code + 1
    if bytes > max_bytes then return end
    local ok, left = pcall(syntax, buf, lang, { line:sub(code) }, { row }, code - 1, remaining)
    remaining = ok and left
    if not remaining then api.nvim_buf_clear_namespace(buf, ns, 0, -1) end
  end
end

local function grep(langs, buf, items, query)
  local lines = show(buf, items, query)
  local highlight = snippets(buf, langs)
  for i, item in ipairs(items) do
    local line = lines[i]
    local path = item:match("^(.-)%z")
    local number, col, code = line:match("│()%d+()│%d+│()", #(path or "") + 1)
    if path and number then
      mark(buf, i - 1, 0, number - 1, "Comment")
      mark(buf, i - 1, number - 1, col - 1, "Number")
      mark(buf, i - 1, col - 1, code - 1, "Comment")
      highlight(path, line, i - 1, code)
    end
  end
end

function M.grep()
  local langs = {}
  return function(...) grep(langs, ...) end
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
  for i, line in ipairs(show(buf, entries, query)) do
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
  ts.start(buf, "diff")
  local bytes, longest = 0, 0
  for i, line in ipairs(item.hunk) do
    local sign = line:sub(1, 1)
    if sign == "+" or sign == "-" then diff_background(buf, #item.header + i - 1, 0, sign) end
    bytes = bytes + #line
    longest = math.max(longest, #line)
  end
  if #item.hunk > 500 or longest > 2000 or bytes > max_bytes then return end
  local ok, complete = pcall(highlight_hunk, buf, item)
  if not ok or not complete then api.nvim_buf_clear_namespace(buf, ns, 0, -1) end
end

return M
