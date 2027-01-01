local api, ts = vim.api, vim.treesitter
local render = require("util.pick.render")
local M = {}

local signs = { ["+"] = "MiniDiffSignAdd", ["-"] = "MiniDiffSignDelete", ["~"] = "MiniDiffSignChange" }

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
    postprocess = require("util.git_hunks"),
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
  local lines = render.show(buf, items, query, true)
  for i, item in ipairs(items) do
    local line = lines[i]
    local start, pos, sign = line:match("():%d+ │ ()([+~-]) ", #item.path + 1)
    if pos then
      render.mark(buf, i - 1, start - 1, pos - 1, "Comment")
      render.mark(buf, i - 1, pos - 1, pos, signs[sign])
      highlight(item.path, line, i - 1, pos + 2)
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
