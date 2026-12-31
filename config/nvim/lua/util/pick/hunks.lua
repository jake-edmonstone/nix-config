local api, ts = vim.api, vim.treesitter
local render = require("util.pick.render")
local M = {}

local signs = { ["+"] = "MiniDiffSignAdd", ["-"] = "MiniDiffSignDelete", ["~"] = "MiniDiffSignChange" }

local function prepare(item)
  local added, removed, snippet, need_code = false, false, nil, true
  for i = 2, #item.hunk do
    local line = item.hunk[i]
    local sign = line:sub(1, 1)
    if sign == "+" or sign == "-" then
      if not added and not removed then item.lnum = math.max(1, item.lnum + i - 2) end
      added = added or sign == "+"
      removed = removed or sign == "-"
      -- Classify the whole hunk, but show code from the edit Enter jumps to.
      if need_code and (not snippet or sign == "+") then
        local code = line:match("^[+-]%s*(%S.*)")
        if code then
          snippet = code
          if sign == "+" then need_code = false end
        end
      end
    elseif sign == " " and (added or removed) then
      need_code = false
    end
    if not need_code and added and removed then break end
  end
  local sign = added and (removed and "~" or "+") or "-"
  local path = item.path:gsub("%c", " ")
  item.text = ("%s:%d │ %s %s"):format(path, item.lnum, sign, snippet or "[whitespace]")
end

-- Git C-quotes paths with control characters, quotes or backslashes even with quotePath=false.
local escapes = { a = "\a", b = "\b", t = "\t", n = "\n", v = "\v", f = "\f", r = "\r" }
local function patch_path(line)
  local path = line:sub(5):gsub("\t$", "")
  if path:sub(1, 1) == '"' then
    path = path:sub(2, -2):gsub(
      "\\([0-7]?[0-7]?.)",
      function(c) return escapes[c] or (#c == 3 and string.char(tonumber(c, 8))) or c end
    )
  end
  return path:match("^[ab]/(.+)$")
end

-- Build searchable labels from changed code before MiniPick indexes the items.
function M.parse(lines)
  local items, path, item = {}
  for _, line in ipairs(lines) do
    if line:find("^diff %-%-") then
      path, item = nil, nil
    elseif line:find("^@@ ") then
      local start = line:match("^@@ %-%d+,?%d* %+(%d+),?%d* @@")
      if path and start then
        item = { path = path, lnum = tonumber(start), hunk = { line } }
        items[#items + 1] = item
      end
    elseif item then
      item.hunk[#item.hunk + 1] = line
    elseif line:find("^%-%-%- ") or line:find("^%+%+%+ ") then
      path = patch_path(line) or path -- Deletions have +++ /dev/null.
    end
  end
  for _, hunk in ipairs(items) do
    prepare(hunk)
  end
  return items
end

function M.pick()
  local root = vim.fs.root(vim.fn.getcwd(), ".git")
  if not root then return vim.notify("Not in a Git repository", vim.log.levels.WARN) end
  return MiniPick.builtin.cli({
    command = {
      "git",
      "-c",
      "core.quotePath=false",
      "diff",
      "--default-prefix",
      "--no-color",
      "--no-ext-diff",
      "-U3",
      "--",
      ".",
    },
    postprocess = M.parse,
  }, { source = { name = "Unstaged Git hunks", cwd = root, show = M.show, preview = M.preview } })
end

local function highlight_change(buf, row, sign)
  render.mark(buf, row, 0, 1, signs[sign])
  api.nvim_buf_set_extmark(buf, render.labels, row, 0, {
    end_row = row + 1,
    end_col = 0,
    hl_eol = true,
    hl_group = sign == "+" and "PickerDiffAdd" or "PickerDiffDelete",
    priority = 202,
  })
end

function M.show(buf, items, query)
  local highlight = render.snippets(buf, {})
  for i, line in ipairs(render.show(buf, items, query, true)) do
    local start, pos, sign = line:match("():%d+ │ ()([+~-]) ", #items[i].path + 1)
    if pos then
      render.mark(buf, i - 1, start - 1, pos - 1, "Comment")
      render.mark(buf, i - 1, pos - 1, pos, signs[sign])
      highlight(items[i].path, line, i - 1, pos + 2)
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
    for i = 2, #item.hunk do
      local line = item.hunk[i]
      local prefix = line:sub(1, 1)
      if prefix == sign or prefix == " " then
        lines[#lines + 1] = line:sub(2)
        rows[#lines] = (prefix == sign or sign == "+") and (i - 2) or false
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
  api.nvim_buf_set_lines(buf, 0, -1, false, vim.list_slice(item.hunk, 2))
  local bytes = 0
  for _, line in ipairs(item.hunk) do
    bytes = bytes + #line
    if #item.hunk > 500 or #line > 2000 or bytes > render.max_bytes then return end
  end
  for i = 2, #item.hunk do
    local sign = item.hunk[i]:sub(1, 1)
    if sign == "+" or sign == "-" then highlight_change(buf, i - 2, sign) end
  end
  local ok, complete = pcall(highlight_hunk, buf, item)
  if not ok or not complete then api.nvim_buf_clear_namespace(buf, render.ns, 0, -1) end
end

return M
