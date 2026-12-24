-- Git status integration for mini.files

local api = vim.api
local entries = require("util.mini-files.entries")
local git = require("util.git_status")
local ns = api.nvim_create_namespace("mini_files_git")
local function set_highlights()
  local palette = vim.g.theme
  api.nvim_set_hl(0, "MiniFilesGitNormal", { fg = palette.foreground })
  api.nvim_set_hl(0, "MiniFilesGitStaged", { fg = palette.green })
  api.nvim_set_hl(0, "MiniFilesGitUnstaged", { fg = palette.red })
  api.nvim_set_hl(0, "MiniFilesGitMixed", { fg = palette.yellow })
  api.nvim_set_hl(0, "MiniFilesGitIgnored", { fg = palette.comment })
end

local git_status_cache = {}
local pending_fetches = {}
local cache_timeout = 10

local function staging(status)
  if git.is_conflict(status) then return false, true end
  local index = status:sub(1, 1)
  return index ~= " " and index ~= "?", status:sub(2, 2) ~= " "
end

local function filename_highlight(status, directory_state)
  if git.is_conflict(status) then return "MiniFilesGitUnstaged" end
  if status == "!!" then
    return "MiniFilesGitIgnored"
  end
  local staged, unstaged = staging(status)
  if directory_state and directory_state.staged ~= nil then
    staged, unstaged = directory_state.staged, directory_state.unstaged
  end
  if staged then
    return unstaged and "MiniFilesGitMixed" or "MiniFilesGitStaged"
  end
  return "MiniFilesGitNormal"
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

local function priority(code)
  return git.is_conflict(code) and 6 or status_priority[code] or 0
end

local function fetch_git_status(cwd, callback)
  local ok = pcall(
    vim.system,
    { "git", "--no-optional-locks", "status", "--ignored", "--porcelain=v1", "-z" },
    { cwd = cwd },
    function(content)
      callback(content.code == 0 and content.stdout or nil)
    end
  )
  if not ok then callback(nil) end
end

local function parse_git_status(content)
  local map = {}
  for code, file in git.entries(content) do
    local path = file:gsub("/$", "")
    -- A file-to-directory change can produce both a direct record and descendants.
    local entry = map[path] or {}
    entry.code = code
    if (code == "??" or code == "!!") and file:sub(-1) == "/" then entry.inherited = code end
    map[path] = entry
    if code ~= "!!" then
      local staged, unstaged = staging(code)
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

-- The first entry may itself be a nested checkout.
local function buffer_root(buf_id)
  local entry = entries.iter(buf_id)()
  return entry and vim.fs.root(vim.fs.dirname(entry.path), ".git")
end

local function update_mini_with_git(buf_id, cwd, git_status)
  vim.schedule(function()
    local cached = git_status_cache[cwd]
    if not cached or cached.status ~= git_status or not api.nvim_buf_is_loaded(buf_id) then
      return
    end

    if buffer_root(buf_id) ~= cwd then
      return
    end

    api.nvim_buf_clear_namespace(buf_id, ns, 0, -1)
    if not next(git_status) then
      return
    end

    local escaped_cwd = vim.pesc(vim.fs.normalize(cwd))
    local lines = api.nvim_buf_get_lines(buf_id, 0, -1, false)
    local rows, has_status = {}, false
    for entry, i in entries.iter(buf_id) do
      local line = lines[i]
      local relative_path = entry.path:gsub("^" .. escaped_cwd .. "/", "")
      local state = git_status[relative_path]
      local status = state and state.code
      if not status then
        for pos in relative_path:gmatch("()/") do
          local parent = git_status[relative_path:sub(1, pos - 1)]
          if parent and parent.inherited then status = parent.inherited end
        end
      end
      local prefix_start, name_start = entries.offsets(line)
      if prefix_start and name_start then
        has_status = has_status or status ~= nil
        rows[#rows + 1] = {
          index = i - 1,
          prefix_start = prefix_start,
          name_start = name_start,
          end_col = #line,
          status = status,
          directory_state = state,
        }
      end
    end
    if not has_status then
      return
    end

    for _, row in ipairs(rows) do
      local status = row.status
      local name_highlight = status and filename_highlight(status, row.directory_state) or "MiniFilesGitNormal"
      local code = status or "  "
      local first, second = code:sub(1, 1), code:sub(2, 2)
      local first_highlight = first == " " and name_highlight or "MiniFilesGitStaged"
      local second_highlight = second == " " and name_highlight or "MiniFilesGitUnstaged"
      if status == "??" or git.is_conflict(status) then
        first_highlight = "MiniFilesGitUnstaged"
      elseif status == "!!" then
        first_highlight, second_highlight = "MiniFilesGitIgnored", "MiniFilesGitIgnored"
      end
      api.nvim_buf_set_extmark(buf_id, ns, row.index, row.prefix_start, {
        virt_text = { { first, first_highlight }, { second, second_highlight }, { " ", name_highlight } },
        virt_text_pos = "inline",
        hl_mode = "replace",
        right_gravity = false,
      })

      if status then
        api.nvim_buf_set_extmark(buf_id, ns, row.index, row.name_start, {
          end_col = row.end_col,
          hl_group = name_highlight,
          priority = 4097,
          right_gravity = false,
        })
      end
    end
  end)
end

local function update_git_status(buf_id)
  if not api.nvim_buf_is_loaded(buf_id) then
    return
  end
  api.nvim_buf_clear_namespace(buf_id, ns, 0, -1)
  local cwd = buffer_root(buf_id)
  if not cwd then
    return
  end

  local current_time = os.time()
  if git_status_cache[cwd] and current_time - git_status_cache[cwd].time < cache_timeout then
    update_mini_with_git(buf_id, cwd, git_status_cache[cwd].status)
    return
  end

  -- Several explorer columns can request the same Git status before it returns.
  if pending_fetches[cwd] then
    pending_fetches[cwd][buf_id] = true
    return
  end

  local waiting = { [buf_id] = true }
  pending_fetches[cwd] = waiting
  fetch_git_status(cwd, function(content)
    -- Cache invalidation replaces pending_fetches. An older callback must not
    -- consume a newer request's waiting buffers.
    if pending_fetches[cwd] ~= waiting then
      return
    end
    pending_fetches[cwd] = nil
    if not content then
      return
    end

    local status = parse_git_status(content)
    git_status_cache[cwd] = { time = os.time(), status = status }
    for waiting_buf in pairs(waiting) do
      update_mini_with_git(waiting_buf, cwd, status)
    end
  end)
end

local function clear_cache()
  git_status_cache = {}
  pending_fetches = {}
end

local M = {}

function M.setup()
  local group = api.nvim_create_augroup("MiniFiles_git", { clear = true })
  set_highlights()

  api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = set_highlights,
  })

  api.nvim_create_autocmd("User", {
    group = group,
    pattern = { "MiniFilesExplorerClose", "MiniFilesAction*" },
    callback = clear_cache,
  })
  api.nvim_create_autocmd("User", {
    group = group,
    pattern = "MiniFilesBufferUpdate",
    callback = function(args) update_git_status(args.data.buf_id) end,
  })
end

return M
