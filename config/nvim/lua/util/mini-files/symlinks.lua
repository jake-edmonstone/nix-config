local api, uv = vim.api, vim.uv
local entries = require("util.mini-files.entries")
local ns = api.nvim_create_namespace("mini_files_symlinks")
local latest = setmetatable({}, { __mode = "v" })

local function draw(buf, parent, links)
  local first = entries.iter(buf)()
  if not first or vim.fs.dirname(first.path) ~= parent then return end
  local files = require("mini.files")
  for row, line in ipairs(api.nvim_buf_get_lines(buf, 0, -1, false)) do
    -- get_fs_entry stats the path. Only verify candidates from the directory scan.
    local _, offset = entries.offsets(line)
    local name = offset and line:sub(offset + 1)
    local entry = links[name] and files.get_fs_entry(buf, row)
    if entry and entry.name == name then
      api.nvim_buf_set_extmark(buf, ns, row - 1, 0, {
        sign_text = "↩",
        sign_hl_group = "MiniDiffSignDelete",
        priority = 1,
      })
      api.nvim_buf_set_extmark(buf, ns, row - 1, offset, {
        end_col = #line,
        hl_group = "MiniDiffSignDelete",
      })
    end
  end
end

local function mark(args)
  local buf = args.data.buf_id
  if not api.nvim_buf_is_loaded(buf) then return end
  local links = {}
  -- The result table doubles as the request identity for stale callbacks.
  latest[buf] = links
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  local first = entries.iter(buf)()
  if not first then return end
  local parent = vim.fs.dirname(first.path)
  uv.fs_scandir(parent, function(err, req)
    if err or latest[buf] ~= links then return end
    local pending = 0
    local function finish()
      if pending ~= 0 or not next(links) then return end
      vim.schedule(function()
        if latest[buf] == links and api.nvim_buf_is_loaded(buf) then draw(buf, parent, links) end
      end)
    end
    while true do
      local name, kind = uv.fs_scandir_next(req)
      if not name then break end
      if kind == "link" then links[name] = true end
      if not kind or kind == "unknown" then
        pending = pending + 1
        local request = uv.fs_lstat(parent .. "/" .. name, function(_, stat)
          if stat and stat.type == "link" then links[name] = true end
          pending = pending - 1
          finish()
        end)
        if not request then pending = pending - 1 end
      end
    end
    finish()
  end)
end

local function setup()
  api.nvim_create_autocmd("User", {
    group = api.nvim_create_augroup("MiniFiles_symlinks", { clear = true }),
    pattern = "MiniFilesBufferUpdate",
    callback = mark,
  })
end

return { setup = setup }
