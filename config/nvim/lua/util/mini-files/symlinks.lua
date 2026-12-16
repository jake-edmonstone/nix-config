-- Symlink indicators for mini.files (async, batched)
--
-- Previously we fired one uv.fs_lstat per directory entry, which on network-
-- backed homes produces a burst of syscalls on every buffer update. readdir(2)
-- already returns d_type on most modern
-- filesystems, so uv.fs_scandir gives us the full set of links in one syscall.
-- We still fall back to fs_lstat for filesystems that report d_type = nil
-- (older NFS setups, some tmpfs configs).

local api = vim.api
local ns = api.nvim_create_namespace("mini_files_symlinks")
local uv = vim.uv
-- Only pending callbacks need to retain their scan token.
local latest = setmetatable({}, { __mode = "v" })

local function mark_symlinks(buf_id)
  if not api.nvim_buf_is_loaded(buf_id) then return end
  local token = {}
  latest[buf_id] = token
  api.nvim_buf_clear_namespace(buf_id, ns, 0, -1)
  local MiniFiles = require("mini.files")
  if api.nvim_buf_line_count(buf_id) == 0 then return end

  -- Every line in a mini.files buffer lives in the same directory; derive the
  -- parent path from the first entry's path.
  local first = MiniFiles.get_fs_entry(buf_id, 1)
  if not first then return end
  local parent = vim.fn.fnamemodify(first.path, ":h")

  uv.fs_scandir(parent, function(scan_err, req)
    if scan_err or not req or latest[buf_id] ~= token then return end

    local links = {}
    local unknown = {}
    while true do
      local name, t = uv.fs_scandir_next(req)
      if not name then break end
      if t == "link" then
        links[name] = true
      elseif t == nil then
        unknown[#unknown + 1] = name
      end
    end

    -- Filesystems that don't return d_type in readdir: one fs_lstat per
    -- unknown entry. Rare on modern disks; common on some network mounts.
    local pending = #unknown
    local function after_unknown_resolved()
      if next(links) == nil then return end
      vim.schedule(function()
        if latest[buf_id] ~= token or not api.nvim_buf_is_loaded(buf_id) then return end
        local current = MiniFiles.get_fs_entry(buf_id, 1)
        if not current or vim.fs.normalize(vim.fn.fnamemodify(current.path, ":h")) ~= vim.fs.normalize(parent) then
          return
        end

        local nlines = api.nvim_buf_line_count(buf_id)
        for i = 1, nlines do
          local entry = MiniFiles.get_fs_entry(buf_id, i)
          if not entry then break end
          if links[entry.name] then
            local line_idx = i - 1
            api.nvim_buf_set_extmark(buf_id, ns, line_idx, 0, {
              sign_text = "↩",
              sign_hl_group = "MiniDiffSignDelete",
              priority = 1,
            })
            local line = api.nvim_buf_get_lines(buf_id, line_idx, line_idx + 1, false)[1]
            if line then
              local _, prefix_end = line:find("^/%d+/.-/")
              if prefix_end then
                local name_start = line:find(entry.name, prefix_end + 1, true)
                if name_start then
                  api.nvim_buf_set_extmark(buf_id, ns, line_idx, name_start - 1, {
                    end_col = name_start + #entry.name - 1,
                    hl_group = "MiniDiffSignDelete",
                  })
                end
              end
            end
          end
        end
      end)
    end

    if pending == 0 then
      after_unknown_resolved()
    else
      for _, name in ipairs(unknown) do
        uv.fs_lstat(parent .. "/" .. name, function(_, stat)
          if stat and stat.type == "link" then links[name] = true end
          pending = pending - 1
          if pending == 0 then after_unknown_resolved() end
        end)
      end
    end
  end)
end

local M = {}

function M.setup()
  local group = api.nvim_create_augroup("MiniFiles_symlinks", { clear = true })

  api.nvim_create_autocmd("User", {
    group = group,
    pattern = "MiniFilesBufferUpdate",
    callback = function(args)
      mark_symlinks(args.data.buf_id)
    end,
  })
end

return M
