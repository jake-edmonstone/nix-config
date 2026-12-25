local M = {}

local conflicts = { DD = true, AU = true, UD = true, UA = true, DU = true, AA = true, UU = true }

function M.is_conflict(code) return conflicts[code] == true end

function M.check_items(cwd, output)
  local items, excerpt = {}, false
  for line in output:gmatch("[^\n]+") do
    -- Only whitespace diagnostics print a '+' source line.
    if not (excerpt and line:sub(1, 1) == "+") then
      local file, lnum, message = line:match("^(.+):(%d+): (.+)$")
      if file then
        items[#items + 1] = { filename = vim.fs.joinpath(cwd, file), lnum = tonumber(lnum), text = message }
        excerpt = message ~= "new blank line at EOF." and message ~= "leftover conflict marker"
      else
        excerpt = false
      end
    else
      excerpt = false
    end
  end
  return items
end

function M.check()
  local cwd = vim.fn.getcwd()
  local opts = { cwd = cwd, text = true, env = { LC_ALL = "C" } }
  vim.system(
    { "git", "diff", "--check", "--relative", "--no-color" },
    opts,
    vim.schedule_wrap(function(result)
      -- Git exits with 2 for check findings. A filename can also start with +.
      if result.code ~= 0 and result.code ~= 2 then
        return vim.notify(vim.trim(result.stderr or "Git diff failed"), vim.log.levels.ERROR)
      end
      if result.code == 0 then return vim.notify("No issues in unstaged diff") end
      local items = M.check_items(cwd, result.stdout)
      if #items == 0 then return vim.notify(result.stdout, vim.log.levels.WARN) end
      vim.fn.setqflist({}, " ", { title = "Git diff --check", items = items })
      vim.cmd.copen()
    end)
  )
end

function M.entries(output)
  local fields = output:gmatch("([^%z]+)%z")
  return function()
    local record = fields()
    if not record then return end
    local status = record:sub(1, 2)
    -- Porcelain -z puts the destination first, then the old path.
    if status:find("[RC]") then fields() end
    return status, record:sub(4)
  end
end

function M.staging(status)
  if M.is_conflict(status) then return false, true end
  local index = status:sub(1, 1)
  return index ~= " " and index ~= "?", status:sub(2, 2) ~= " "
end

local status_priority = {
  ["MM"] = 5,
  ["M "] = 5,
  [" M"] = 5,
  ["A "] = 4,
  ["AM"] = 4,
  ["AD"] = 4,
  ["R "] = 3,
  ["RM"] = 3,
  ["RD"] = 3,
  ["??"] = 2,
  [" D"] = 1,
  ["D "] = 1,
}

local function priority(code) return M.is_conflict(code) and 6 or status_priority[code] or 0 end

function M.aggregate(content)
  local map = {}
  for code, file in M.entries(content) do
    local path = file:gsub("/$", "")
    -- A file-to-directory change can produce both a direct record and descendants.
    local entry = map[path] or {}
    entry.code = code
    if (code == "??" or code == "!!") and file:sub(-1) == "/" then entry.inherited = code end
    map[path] = entry
    if code ~= "!!" then
      local staged, unstaged = M.staging(code)
      for pos in path:gmatch("()/") do
        local dir = path:sub(1, pos - 1)
        local state = map[dir] or { code = code }
        state.staged = state.staged or staged
        state.unstaged = state.unstaged or unstaged
        if priority(code) > priority(state.code) then state.code = code end
        map[dir] = state
      end
    end
  end
  return map
end

function M.pick()
  local root = vim.fs.root(vim.fn.getcwd(), ".git")
  if not root then return vim.notify("Not in a Git repository", vim.log.levels.WARN) end
  local ns = vim.api.nvim_create_namespace("git_status_picker")
  MiniPick.builtin.cli({
    command = { "git", "--no-optional-locks", "status", "--porcelain=v1", "-z", "-uall" },
    postprocess = function(lines)
      local items = {}
      for status, path in M.entries(table.concat(lines, "\n")) do
        items[#items + 1] = { text = status .. " " .. vim.fn.strtrans(path), path = path }
      end
      return items
    end,
  }, {
    source = {
      name = "Git status",
      cwd = root,
      show = function(buf, items, query)
        MiniPick.default_show(buf, items, query)
        vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
        for i, item in ipairs(items) do
          local code = item.text:sub(1, 2)
          local staged = M.staging(code)
          vim.api.nvim_buf_set_extmark(buf, ns, i - 1, 0, {
            end_col = 1,
            hl_group = staged and "MiniFilesGitStaged" or "MiniFilesGitUnstaged",
          })
          vim.api.nvim_buf_set_extmark(buf, ns, i - 1, 1, { end_col = 2, hl_group = "MiniFilesGitUnstaged" })
        end
      end,
    },
  })
end

return M
