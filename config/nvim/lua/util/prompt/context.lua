local M = {}

local api = vim.api

--- Context providers — each returns a string or nil.
--- Output uses Claude Code's @file#Lstart-end mention syntax (per VS Code extension docs).

--- Returns the relative path of the current buffer, or nil for unnamed/special buffers.
local function buf_path()
  if vim.bo.buftype ~= "" then return nil end
  local name = api.nvim_buf_get_name(0)
  if name == "" then return nil end
  return vim.fn.fnamemodify(name, ":.")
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

M.contexts = {
  ["@buffer"] = function()
    local path = buf_path()
    if not path then return nil end
    return "@" .. path
  end,
  ["@cursor"] = function()
    local path = buf_path()
    if not path then return nil end
    local line = api.nvim_win_get_cursor(0)[1]
    return string.format("@%s#L%d", path, line)
  end,
  ["@selection"] = function()
    local path = buf_path()
    if not path then return nil end
    local s, e = M.selection_lines()
    if not s then return nil end
    return string.format("@%s#L%d-%d", path, s, e)
  end,
  ["@diagnostic"] = function()
    local path = buf_path()
    if not path then return nil end
    local lnum = api.nvim_win_get_cursor(0)[1] - 1
    local diags = vim.diagnostic.get(0, { lnum = lnum })
    if #diags == 0 then return nil end
    local parts = {}
    for _, d in ipairs(diags) do
      parts[#parts + 1] = string.format("@%s#L%d: %s", path, d.lnum + 1, d.message:gsub("%s+", " "))
    end
    return table.concat(parts, "; ")
  end,
  ["@diagnostics"] = function()
    local path = buf_path()
    if not path then return nil end
    local diags = vim.diagnostic.get(0)
    if #diags == 0 then return nil end
    local parts = {}
    for _, d in ipairs(diags) do
      parts[#parts + 1] = string.format("@%s#L%d: %s", path, d.lnum + 1, d.message:gsub("%s+", " "))
    end
    return table.concat(parts, "\n")
  end,
  -- @diff is resolved ASYNCHRONOUSLY in inject() below — git diff can take
  -- seconds on slow/large repos and a synchronous :wait() blocks the editor.
  -- Keep a stub here so M.names includes "@diff" for highlighting.
  ["@diff"] = function() return nil end,
}

-- Computed once — contexts is static
M.names = vim.tbl_keys(M.contexts)
table.sort(M.names, function(a, b) return #a > #b end)

M.pattern = "@[%w_]+"

--- Replace original tokens only, leaving inserted context untouched.
--- Invokes cb(result) when done. Asynchronous because @diff shells out to git,
--- which can take multiple seconds on large repos; we don't want to freeze the
--- editor on `:wait()`. All other placeholders resolve synchronously.
function M.inject(prompt, source_win, cb)
  if not api.nvim_win_is_valid(source_win) then
    vim.notify("Prompt source window no longer exists", vim.log.levels.WARN)
    return
  end
  api.nvim_set_current_win(source_win)
  local source_name = api.nvim_buf_get_name(api.nvim_win_get_buf(source_win))
  local git_cwd = source_name ~= "" and vim.fs.dirname(source_name) or nil
  local failed = {}

  local requested, values = {}, {}
  for key in prompt:gmatch(M.pattern) do requested[key] = true end

  -- Resolve synchronous placeholders first. @diff is handled below.
  for _, key in ipairs(M.names) do
    if key ~= "@diff" and requested[key] then
      local val = M.contexts[key]()
      if val then
        values[key] = val
      else
        failed[#failed + 1] = key
      end
    end
  end

  local function finalize()
    if #failed > 0 then
      vim.notify("Could not resolve: " .. table.concat(failed, ", "), vim.log.levels.WARN)
    end
    cb((prompt:gsub(M.pattern, values)))
  end

  if requested["@diff"] then
    vim.system({ "git", "--no-pager", "diff" }, { text = true, cwd = git_cwd }, function(obj)
      vim.schedule(function()
        if obj.code == 0 and obj.stdout and obj.stdout ~= "" then
          values["@diff"] = obj.stdout
        else
          failed[#failed + 1] = "@diff"
        end
        finalize()
      end)
    end)
  else
    finalize()
  end
end

return M
