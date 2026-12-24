-- Simulate the owning TUI and stop at
-- the snapshot directory check so this never writes to the real session store.
local function check_resume()
  local function overlay(t) return setmetatable({}, { __index = t }) end
  local api, fn, uv = overlay(vim.api), overlay(vim.fn), overlay(vim.uv)
  local mode, writes, pending = "c", 0, nil
  api.nvim_list_uis = function() return { { stdout_tty = true, chan = 1 } } end
  api.nvim_get_chan_info = function()
    return { stream = "stdio", client = { name = "nvim-tui", attributes = { pid = vim.uv.os_getppid() } } }
  end
  fn.mode = function() return mode end
  fn.mkdir = function() writes = writes + 1 end
  uv.fs_lstat = function() return nil end
  uv.new_timer = function()
    return {
      start = function(_, _, _, callback) pending = callback end,
      stop = function() pending = nil end,
      close = function() end,
    }
  end
  local mock = overlay(vim)
  mock.api, mock.fn, mock.uv, mock.env = api, fn, uv, { OSC7577_TOKEN = ("a"):rep(32) }
  local chunk = assert(loadfile(assert(api.nvim_get_runtime_file("lua/config/rex_resume.lua", false)[1])))
  setfenv(chunk, setmetatable({ vim = mock }, { __index = _G }))()
  assert(not mock.env.OSC7577_TOKEN)
  local function focus_lost()
    api.nvim_exec_autocmds("FocusLost", { group = "RexResume" })
  end
  focus_lost()
  assert(writes == 0 and pending)
  mode = "n"
  pending()
  assert(vim.wait(500, function() return writes == 1 end))
  mode = "c"
  focus_lost()
  pending() -- Callback already queued before the immediate save.
  mode = "n"
  focus_lost()
  local drained = false
  vim.schedule(function() drained = true end)
  assert(vim.wait(500, function() return drained end))
  assert(not pending and writes == 2, "duplicate snapshot after focus loss")
  api.nvim_del_augroup_by_name("RexResume")
end

-- Exercise the FileType sequence from :restart before scheduled setup runs.
local ok, err = pcall(function()
  vim.bo.filetype = "typst"
  assert(vim.fn.maparg("$", "i", false, true).buffer == 1)
  vim.bo.filetype = "typst"
  assert(vim.fn.maparg("$", "i", false, true).buffer == 1)
  vim.bo.filetype = "text"
  assert(vim.fn.maparg("$", "i", false, true).buffer ~= 1)
  vim.bo.filetype = "bigfile"
  assert(vim.b.minicompletion_disable and vim.b.minidiff_disable)
  vim.bo.filetype = "text"
  assert(not vim.b.minicompletion_disable and not vim.b.minidiff_disable)

  local initial = vim.api.nvim_get_current_win()
  vim.cmd("vsplit tests/README.md")
  local drained = false
  vim.schedule(function() drained = true end)
  assert(vim.wait(1000, function() return drained end))
  assert(vim.api.nvim_win_is_valid(initial), "cleanup closed an intentional split")
  check_resume()
end)
if not ok then
  vim.api.nvim_err_writeln(tostring(err))
  vim.cmd.cquit()
end
