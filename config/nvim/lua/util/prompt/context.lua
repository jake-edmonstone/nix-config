local M = {}

local api = vim.api

--- Context providers — each returns a string or nil.
--- Output uses path:start-end references.

--- Returns the relative path of the current buffer, or nil for unnamed/special buffers.
local function buf_path()
  if vim.bo.buftype ~= "" then return nil end
  local name = api.nvim_buf_get_name(0)
  if name == "" then return nil end
  local path = vim.fn.fnamemodify(name, ":.")
  if path:find('[%s"]') then return string.format("%q", path) end
  return path
end

function M.selection_lines()
  local mode = api.nvim_get_mode().mode
  local s, e
  if mode:match("[vV\22]") then
    s = vim.fn.getpos("v")[2]
    e = vim.fn.getpos(".")[2]
  else
    s = vim.fn.getpos("'<")[2]
    e = vim.fn.getpos("'>")[2]
  end
  if s == 0 or e == 0 then return nil end
  return math.min(s, e), math.max(s, e)
end

local function diagnostics(path, line)
  local parts = {}
  for _, d in ipairs(vim.diagnostic.get(0, { lnum = line })) do
    parts[#parts + 1] = string.format("%s:%d: %s", path, d.lnum + 1, d.message:gsub("%s+", " "))
  end
  if #parts > 0 then return table.concat(parts, line and "; " or "\n") end
end

local contexts = {
  ["@buffer"] = function(path) return path end,
  ["@cursor"] = function(path) return string.format("%s:%d", path, vim.fn.line(".")) end,
  ["@selection"] = function(path)
    local first, last = M.selection_lines()
    if first then return string.format("%s:%d-%d", path, first, last) end
  end,
  ["@diagnostic"] = function(path) return diagnostics(path, vim.fn.line(".") - 1) end,
  ["@diagnostics"] = function(path) return diagnostics(path) end,
}

-- Computed once — contexts is static
M.names = vim.tbl_keys(contexts)
table.sort(M.names, function(a, b) return #a > #b end)

M.pattern = "@[%w_]+"

local function boundary(text, pos) return pos == 1 or not text:sub(pos - 1, pos - 1):match("[%w_]") end

function M.prefix(text)
  local pos, prefix = text:match("()(@[%w_]*)$")
  if pos and boundary(text, pos) then return prefix end
end

--- Replace original tokens only, leaving inserted context untouched.
function M.inject(prompt, source_win, source_buf)
  if not api.nvim_win_is_valid(source_win) then
    vim.notify("Prompt source window no longer exists", vim.log.levels.WARN)
    return
  end
  if source_buf and api.nvim_win_get_buf(source_win) ~= source_buf then
    vim.notify("Prompt source window changed buffers", vim.log.levels.WARN)
    return
  end
  api.nvim_set_current_win(source_win)
  local path = buf_path()
  local failed, values = {}, {}
  local result = prompt:gsub("()(" .. M.pattern .. ")", function(pos, key)
    if not boundary(prompt, pos) then return end
    local resolve = contexts[key]
    if not resolve then return end
    if not values[key] then
      values[key] = path and resolve(path)
      if not values[key] then
        failed[#failed + 1] = key
        values[key] = key
      end
    end
    return values[key]
  end)
  if #failed > 0 then vim.notify("Could not resolve: " .. table.concat(failed, ", "), vim.log.levels.WARN) end
  return result
end

return M
