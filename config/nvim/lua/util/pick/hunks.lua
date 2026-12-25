local api, ts = vim.api, vim.treesitter
local render = require("util.pick.render")
local M = {}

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
  api.nvim_buf_set_extmark(buf, render.labels, row, col, {
    end_row = row + 1,
    end_col = 0,
    hl_eol = true,
    hl_group = sign == "+" and "PickerDiffAdd" or "PickerDiffDelete",
    priority = 202,
  })
end

function M.hunks(buf, items, query)
  local highlight = render.snippets(buf, {})
  local entries = vim.tbl_map(function(item) return { path = item.path, text = hunk_label(item) } end, items)
  for i, line in ipairs(render.show(buf, entries, query, true)) do
    local start, minus, plus, stop, finish = line:match(hunk_range)
    if minus then
      render.mark(buf, i - 1, start - 1, minus - 1, "Comment")
      render.mark(buf, i - 1, minus - 1, plus - 2, "MiniDiffSignDelete")
      render.mark(buf, i - 1, plus - 1, stop - 1, "MiniDiffSignAdd")
      render.mark(buf, i - 1, stop - 1, finish - 1, "Comment")
      local sign = line:sub(finish + 1, finish + 1)
      if sign == "+" or sign == "-" then
        diff_background(buf, i - 1, finish, sign)
        highlight(items[i].path, line, i - 1, finish + 3)
      end
    end
  end
end

local function highlight_hunk(buf, item)
  local lang = render.language(item.path)
  if not lang or not ts.language.add(lang) then return end

  -- Parse each revision separately, keeping context on both sides of the edit.
  local remaining = render.max_marks
  for _, sign in ipairs({ "-", "+" }) do
    local lines, rows = {}, {}
    for i, line in ipairs(item.hunk) do
      local prefix = line:sub(1, 1)
      if prefix == sign or prefix == " " then
        lines[#lines + 1] = line:sub(2)
        rows[#lines] = (prefix == sign or sign == "+") and (#item.header + i - 1) or false
      end
    end
    remaining = render.syntax(buf, lang, lines, rows, 1, remaining)
    if not remaining then return end
  end
  return true
end

function M.preview(buf, item)
  api.nvim_buf_clear_namespace(buf, render.labels, 0, -1)
  api.nvim_buf_clear_namespace(buf, render.ns, 0, -1)
  api.nvim_buf_set_lines(buf, 0, -1, false, vim.list_extend(vim.deepcopy(item.header), item.hunk))
  local bytes = 0
  for _, line in ipairs(item.hunk) do
    bytes = bytes + #line
    if #item.hunk > 500 or #line > 2000 or bytes > render.max_bytes then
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
  if not ok or not complete then api.nvim_buf_clear_namespace(buf, render.ns, 0, -1) end
end

return M
