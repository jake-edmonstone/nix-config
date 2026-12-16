-- Git status integration for mini.files

local api = vim.api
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
  local index = status:sub(1, 1)
  return index ~= " " and index ~= "U" and index ~= "?", status:sub(2, 2) ~= " "
end

local function filename_highlight(status, directory_state)
  if status == "!!" then
    return "MiniFilesGitIgnored"
  end
  local staged, unstaged = staging(status)
  if directory_state then
    staged, unstaged = directory_state.staged, directory_state.unstaged
  end
  if staged then
    return unstaged and "MiniFilesGitMixed" or "MiniFilesGitStaged"
  end
  return "MiniFilesGitNormal"
end

local status_priority = {
  ["UU"] = 6,
  ["UA"] = 6,
  ["U "] = 6,
  ["MM"] = 5,
  ["M "] = 5,
  [" M"] = 5,
  ["A "] = 4,
  ["AA"] = 4,
  ["AM"] = 4,
  ["AD"] = 4,
  ["R "] = 3,
  ["RM"] = 3,
  ["RD"] = 3,
  ["??"] = 2,
  [" D"] = 1,
  ["D "] = 1,
}

local function fetch_git_status(cwd, callback)
  vim.system(
    { "git", "--no-optional-locks", "status", "--ignored", "--porcelain=v1", "-z" },
    { cwd = cwd },
    function(content)
      callback(content.code == 0 and content.stdout or nil)
    end
  )
end

local function add_status(git_status_map, untracked_dirs, directory_states, status, file_path)
  local is_untracked_dir = status == "??" and file_path:sub(-1) == "/"
  file_path = file_path:gsub("/$", "")
  if is_untracked_dir then
    untracked_dirs[file_path] = true
  end

  local parts = vim.split(file_path, "/", { plain = true })
  git_status_map[file_path] = status

  if status == "!!" then
    return
  end
  local priority = status_priority[status] or 0
  local staged, unstaged = staging(status)
  for i = 1, #parts - 1 do
    local current_key = table.concat(parts, "/", 1, i)
    local state = directory_states[current_key] or { staged = false, unstaged = false }
    state.staged = state.staged or staged
    state.unstaged = state.unstaged or unstaged
    directory_states[current_key] = state
    local existing = git_status_map[current_key]
    if not existing or (status_priority[existing] or 0) < priority then
      git_status_map[current_key] = status
    end
  end
end

local function parse_git_status(content)
  local git_status_map = {}
  local untracked_dirs = {}
  local directory_states = {}
  local offset = 1

  while offset <= #content do
    local terminator = content:find("\0", offset, true)
    if not terminator then
      break
    end
    local record = content:sub(offset, terminator - 1)
    offset = terminator + 1

    local status = record:sub(1, 2)
    local file_path = record:sub(4)
    if #status == 2 and file_path ~= "" then
      add_status(git_status_map, untracked_dirs, directory_states, status, file_path)

      -- In porcelain -z output, rename/copy records are followed by the old
      -- path as a second NUL-delimited field. The first path is the destination.
      if status:find("[RC]") then
        local old_path_end = content:find("\0", offset, true)
        if not old_path_end then
          break
        end
        offset = old_path_end + 1
      end
    end
  end

  return { status_map = git_status_map, untracked_dirs = untracked_dirs, directory_states = directory_states }
end

-- The first entry may itself be a nested checkout.
local function buffer_root(buf_id)
  local entry = require("mini.files").get_fs_entry(buf_id, 1)
  return entry and vim.fs.root(vim.fs.dirname(entry.path), ".git")
end

local function update_mini_with_git(buf_id, cwd, git_status)
  vim.schedule(function()
    local cached = git_status_cache[cwd]
    if not cached or cached.status ~= git_status or not api.nvim_buf_is_loaded(buf_id) then
      return
    end

    local MiniFiles = require("mini.files")
    if buffer_root(buf_id) ~= cwd then
      return
    end

    api.nvim_buf_clear_namespace(buf_id, ns, 0, -1)
    if not next(git_status.status_map) then
      return
    end

    local escaped_cwd = vim.pesc(vim.fs.normalize(cwd))
    local lines = api.nvim_buf_get_lines(buf_id, 0, -1, false)
    local status_map_by_path = git_status.status_map
    local untracked_dirs = git_status.untracked_dirs or {}
    local directory_states = git_status.directory_states or {}

    local rows, has_status = {}, false
    for i, line in ipairs(lines) do
      local entry = MiniFiles.get_fs_entry(buf_id, i)
      if not entry then
        break
      end

      local relative_path = entry.path:gsub("^" .. escaped_cwd .. "/", "")
      local status = status_map_by_path[relative_path]
      if not status then
        local parent = relative_path
        while true do
          parent = parent:match("^(.+)/[^/]+$")
          if not parent then
            break
          end
          if untracked_dirs[parent] then
            status = "??"
            break
          end
        end
      end

      local _, prefix_start = line:find("^/%d+/")
      local _, name_start = line:find("^/%d+/.-/")
      if prefix_start and name_start then
        has_status = has_status or status ~= nil
        rows[#rows + 1] = {
          index = i - 1,
          prefix_start = prefix_start,
          name_start = name_start,
          end_col = #line,
          status = status,
          directory_state = directory_states[relative_path],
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
      if status == "??" then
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
    pattern = "MiniFilesExplorerClose",
    callback = clear_cache,
  })

  api.nvim_create_autocmd("User", {
    group = group,
    pattern = "MiniFilesBufferUpdate",
    callback = function(args)
      update_git_status(args.data.buf_id)
    end,
  })

  api.nvim_create_autocmd("User", {
    group = group,
    pattern = {
      "MiniFilesActionCreate",
      "MiniFilesActionDelete",
      "MiniFilesActionRename",
      "MiniFilesActionCopy",
      "MiniFilesActionMove",
    },
    callback = clear_cache,
  })
end

return M
