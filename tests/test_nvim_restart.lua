-- Simulate the owning TUI with a disposable state directory and a fixed clock.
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
  local now, reports = 10, {}
  mock.v = { this_session = "original", dying = 0, exitreason = "quit" }
  mock.o = { sessionoptions = "terminal" }
  api.nvim_ui_send = function(report) reports[#reports + 1] = report end
  local state = vim.fn.tempname()
  fn.stdpath = function() return state end
  local chunk = assert(loadfile(assert(api.nvim_get_runtime_file("lua/config/rex_resume.lua", false)[1])))
  setfenv(chunk, setmetatable({ vim = mock, os = { time = function() return now end } }, { __index = _G }))()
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
  fn.mkdir, uv.fs_lstat = vim.fn.mkdir, vim.uv.fs_lstat
  local owner = api.nvim_list_uis
  api.nvim_list_uis = function() return { owner()[1], owner()[1] } end
  focus_lost()
  assert(vim.fn.isdirectory(state) == 0, "multiple UIs must not save a session")
  api.nvim_list_uis = owner

  local failed, cleared = false, false
  mock.system = function(args)
    assert(args[1] == "trash" and args[2]:find(state, 1, true) == 1)
    failed = true
  end
  fn.argc, fn.argv, fn.isdirectory = function() return 1 end, function() return "." end, vim.fn.isdirectory
  mock.cmd = function(cmd)
    if cmd == "%argdel" then cleared = true; return end
    assert(mock.o.sessionoptions == "blank,buffers,curdir,folds,tabpages,winsize")
    mock.v.this_session = "changed"
    error("simulated mksession failure")
  end
  api.nvim_exec_autocmds("VimEnter", { group = "RexResume" })
  assert(cleared and vim.wait(1000, function() return failed end))
  assert(#reports == 0 and mock.v.this_session == "original" and mock.o.sessionoptions == "terminal")

  local session, options = vim.v.this_session, vim.o.sessionoptions
  mock.v, mock.o, mock.cmd = vim.v, vim.o, vim.cmd
  focus_lost()
  assert(vim.v.this_session == session and vim.o.sessionoptions == options)
  assert(#reports == 1 and reports[1]:find("argv=", 1, true))
  local snapshots = vim.fn.glob(state .. "/osc7577/*.vim", false, true)
  assert(#snapshots == 1 and vim.fn.getfsize(snapshots[1]) > 0)
  focus_lost()
  assert(#reports == 1 and vim.fn.filereadable(snapshots[1]) == 1)
  mock.v = { dying = 0, exitreason = "quit" }
  now = now + 1
  api.nvim_exec_autocmds("VimLeavePre", { group = "RexResume" })
  assert(#reports == 2 and reports[2]:find("clear=1", 1, true))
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
  vim.cmd("vsplit tests/test_nvim.lua")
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
