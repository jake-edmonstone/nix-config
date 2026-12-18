return function(b)
  local api, now = vim.api, vim.uv.hrtime
  local win, main = api.nvim_get_current_win(), api.nvim_get_current_buf()
  local cwd = vim.fn.getcwd()
  local deadline = now() + 9500e6
  local rounds = math.min(b.n, 6)

  local function wait_for(check)
    local ms = math.min(800, math.floor((deadline - now()) / 1e6))
    assert(ms > 0 and vim.wait(ms, check, 5), "readiness timeout")
  end

  local function run(name, fn, cleanup)
    if vim.env.BENCH_MODE == "clean" then return b.skip(name, "plugin unavailable") end
    if now() >= deadline then return b.skip(name, "time budget") end
    local ok, err = pcall(fn)
    if cleanup then pcall(cleanup) end
    pcall(api.nvim_set_current_win, win)
    if not ok then b.skip(name, tostring(err):match("[^\n]+")) end
  end

  local files
  run("mini.files.open", function()
    files = require("mini.files")
    local pending = { git = true, symlinks = true }
    for _ = 1, rounds do
      if now() >= deadline then break end
      local start = now()
      files.open(cwd .. "/tree", false)
      local buf = api.nvim_get_current_buf()
      assert(vim.bo[buf].filetype == "minifiles", "explorer unavailable")
      vim.cmd.redraw()
      b.record("mini.files.open", (now() - start) / 1e6)
      -- Both decorations race from the same open, so poll them together.
      local missing = vim.deepcopy(pending)
      local namespaces = api.nvim_get_namespaces()
      vim.wait(math.max(0, math.min(800, math.floor((deadline - now()) / 1e6))), function()
        for kind in pairs(missing) do
          local ns = namespaces["mini_files_" .. kind]
          if ns and api.nvim_buf_get_extmarks(buf, ns, 0, -1, { limit = 1 })[1] then
            b.record("mini.files." .. kind, (now() - start) / 1e6)
            missing[kind] = nil
          end
        end
        return not next(missing)
      end, 5)
      for kind in pairs(missing) do
        b.skip("mini.files." .. kind, "no indicators")
        pending[kind] = nil
      end
      files.close()
    end
  end, function()
    if files and files.get_explorer_state() then files.close() end
  end)

  run("hunk.next", function()
    local diff = require("mini.diff")
    wait_for(function()
      local data = diff.get_buf_data(main)
      return data and #data.hunks >= b.n
    end)
    local samples = {}
    for i = 1, b.n do
      local target = 6 + 10 * (i - 1)
      api.nvim_win_set_cursor(0, { target - 5, 0 })
      local start = now()
      diff.goto_hunk("next", { wrap = false, n_times = 1 })
      samples[i] = (now() - start) / 1e6
      assert(vim.fn.line(".") == target, ("expected %d, got %d"):format(target, vim.fn.line(".")))
    end
    for _, ms in ipairs(samples) do b.record("hunk.next", ms) end
  end)

  run("hunk.overlay", function()
    local diff = require("mini.diff")
    assert(diff.get_buf_data(main) and #diff.get_buf_data(main).hunks > 0, "no hunks")
    b.measure("hunk.overlay", b.n, function()
      diff.toggle_overlay(main)
      vim.cmd.redraw()
      diff.toggle_overlay(main)
      vim.cmd.redraw()
    end)
  end)

  for _, source in ipairs({ "files", "grep", "git_status" }) do
    local name = "mini.pick." .. source
    run(name, function()
      local pick = require("mini.pick")
      local open = pick.builtin[source] or require("util.git_status").pick
      for _ = 1, rounds do
        if now() >= deadline then break end
        local start, elapsed = now(), nil
        -- MiniPick blocks until selection or cancellation. Stop at the first match.
        local function check()
          if not pick.is_picker_active() then return end
          if pick.get_picker_matches().current then
            vim.cmd.redraw()
            elapsed = (now() - start) / 1e6
          elseif now() < math.min(deadline, start + 800e6) then
            return vim.defer_fn(check, 5)
          end
          pick.stop()
        end
        vim.schedule(check)
        open(source == "grep" and { pattern = "local function" } or nil)
        assert(elapsed, "no picker results")
        b.record(name, elapsed)
      end
    end)
  end

  local trouble, ns
  local opts = { mode = "diagnostics", filter = { buf = main }, focus = false }
  run("trouble.diagnostics", function()
    trouble = require("trouble")
    ns = api.nvim_create_namespace("bench_navigation")
    local items = {}
    for i = 1, 100 do
      items[i] = { lnum = i - 1, col = 0, message = "Bench diagnostic " .. i }
    end
    vim.diagnostic.set(ns, main, items)
    for _ = 1, rounds do
      if now() >= deadline then break end
      b.measure("trouble.diagnostics", 1, function()
        trouble.open(opts)
        wait_for(function()
          return trouble.is_open(opts) and #trouble.get_items(opts) >= #items
        end)
        vim.cmd.redraw()
      end)
      trouble.close(opts)
    end
  end, function()
    if ns then vim.diagnostic.reset(ns, main) end
    if trouble then trouble.close(opts) end
  end)
end
