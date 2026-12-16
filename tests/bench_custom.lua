local api = vim.api

-- Run the real snapshot callback with no access to the editor, filesystem or TUI.
local function rex_snapshot()
  local path = assert(api.nvim_get_runtime_file("lua/config/rex_resume.lua", false)[1], "no Rex module")
  local save, saved, reported
  local function noop() end
  local mock = {
    env = { OSC7577_TOKEN = string.rep("x", 32) },
    o = {}, v = {}, base64 = { encode = vim.base64.encode }, tbl_map = vim.tbl_map,
    cmd = function() saved = true end,
    fn = {
      stdpath = function() return "/mock" end, mkdir = noop,
      mode = function() return "n" end, getcmdwintype = function() return "" end,
      fnameescape = function(s) return s end, sha256 = vim.fn.sha256,
    },
    uv = {
      os_getppid = function() return 42 end, getuid = function() return 1 end,
      fs_lstat = function() return { type = "directory", uid = 1, mode = 448 } end,
      fs_mkstemp = function() return 1, "/mock/snapshot" end, fs_close = noop,
      fs_rename = function() return true end,
    },
    api = {
      nvim_create_augroup = noop,
      nvim_create_autocmd = function(events, opts)
        if type(events) == "table" and events[1] == "FocusLost" then save = opts.callback end
      end,
      nvim_list_uis = function() return { { stdout_tty = true, chan = 1 } } end,
      nvim_get_chan_info = function()
        return { stream = "stdio", client = { name = "nvim-tui", attributes = { pid = 42 } } }
      end,
      nvim_ui_send = function() reported = true end,
    },
  }
  local chunk = assert(loadfile(path))
  setfenv(chunk, { vim = mock, bit = bit, os = { time = function() return 123 end },
    pcall = pcall, table = { concat = table.concat } })
  return function()
    save, saved, reported = nil, false, false
    mock.env.OSC7577_TOKEN = string.rep("x", 32)
    chunk()
    assert(save, "no snapshot callback")()
    assert(saved and reported, "snapshot did not complete")
  end
end

return function(b)
  local deadline = vim.uv.hrtime() + 9e9
  local function bench(name, setup)
    if vim.env.BENCH_MODE == "clean" then return b.skip(name, "vanilla Neovim") end
    local ok, err = pcall(function()
      local run = setup()
      b.measure(name, name == "markdown.first_render" and 1 or b.n, function(i)
        assert(vim.uv.hrtime() < deadline, "custom benchmark time limit")
        run(i)
      end)
    end)
    if not ok then b.skip(name, tostring(err):match("^[^\n]+")) end
  end

  bench("rex.snapshot_mock", rex_snapshot)
  bench("which_key.refresh", function()
    local buffers = require("which-key.buf")
    return function() assert(buffers.get({ mode = "n", update = true }), "which-key disabled") end
  end)

  local win = api.nvim_get_current_win()
  bench("prompt.open_cancel", function()
    local prompt = require("util.prompt")
    return function()
      local ok, err = pcall(function()
        prompt.ask("Explain @file and suggest a test")
        assert(api.nvim_get_current_win() ~= win, "prompt did not open")
        vim.cmd.stopinsert()
        assert(vim.fn.maparg("q", "n", false, true).callback, "no cancel mapping")()
      end)
      if not ok then
        vim.cmd.stopinsert()
        if api.nvim_get_current_win() ~= win then api.nvim_win_close(0, true) end
        error(err)
      end
    end
  end)

  -- Avoid FileType hooks that start language servers or install parsers.
  local function fixture(name, file, ft, setup)
    local original, view = api.nvim_get_current_buf(), vim.fn.winsaveview()
    local buf
    bench(name, function()
      buf = api.nvim_create_buf(false, true)
      api.nvim_buf_set_lines(buf, 0, -1, false, vim.fn.readfile(file))
      vim.cmd("noautocmd keepalt hide buffer " .. buf)
      vim.cmd("noautocmd setlocal filetype=" .. ft)
      return setup(buf)
    end)
    if buf and api.nvim_get_current_buf() == buf then
      vim.cmd("noautocmd keepalt hide buffer " .. original)
      vim.fn.winrestview(view)
    end
    if buf and api.nvim_buf_is_valid(buf) then api.nvim_buf_delete(buf, { force = true }) end
  end

  for _, command in ipairs({ "Preamble", "MyTable 7 3" }) do
    fixture("typst." .. command:match("%w+"), "main.typ", "typst", function(buf)
      vim.cmd("runtime! after/ftplugin/typst.lua")
      local cmd = command:match("%w+")
      assert(api.nvim_buf_get_commands(buf, {})[cmd], "missing " .. cmd)
      local last = api.nvim_buf_line_count(buf)
      return function()
        api.nvim_buf_set_lines(buf, last, -1, false, { "" })
        api.nvim_win_set_cursor(win, { last + 1, 0 })
        vim.cmd(command)
      end
    end)
  end

  fixture("markdown.first_render", "main.md", "markdown", function(buf)
    if vim.env.BENCH_MODE == "nvim" then vim.cmd("packadd! render-markdown.nvim") end
    local markdown = require("render-markdown")
    if not markdown.initialized then markdown.setup({ latex = { enabled = false } }) end
    local render = require("render-markdown.api").render
    assert(vim.treesitter.get_parser(buf, "markdown"), "missing markdown parser")
    local ctx = { buf = buf, win = win, force = true, config = {
      enabled = true, latex = { enabled = false },
    } }
    return function()
      render(ctx)
      assert(vim.wait(500, function()
        for name, ns in pairs(api.nvim_get_namespaces()) do
          if name:lower():find("markdown") and api.nvim_buf_get_extmarks(buf, ns, 0, -1, { limit = 1 })[1] then
            return true
          end
        end
      end, 5), "no Markdown decorations")
    end
  end)
end
