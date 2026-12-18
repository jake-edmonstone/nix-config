return function(b)
  local api, diag = vim.api, vim.diagnostic
  local buf, cursor = api.nvim_get_current_buf(), api.nvim_win_get_cursor(0)
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  local modified = vim.bo[buf].modified
  local function now() return vim.uv.hrtime() / 1e6 end
  local deadline = now() + 25000
  local function budget(cap)
    local ms = math.floor(math.min(cap, deadline - now()))
    assert(ms > 0, "language budget exhausted")
    return ms
  end
  local function run(name, fn)
    local ok, err = pcall(function()
      budget(1)
      fn(name)
    end)
    if not ok then b.skip(name, tostring(err)) end
    return ok
  end
  local function sample(name, fn)
    run(name, function()
      for i = 1, b.n do
        budget(1)
        local start = now()
        fn(i)
        b.record(name, now() - start)
      end
    end)
  end

  local client
  local doc = vim.lsp.util.make_text_document_params(buf)
  local sqrt = assert(lines[1]:find("sqrt", 1, true)) - 1
  local function request(method, col, timeout)
    assert(client and client:supports_method(method, buf), "unsupported " .. method)
    local params = { textDocument = doc }
    if col then params.position = { line = 0, character = col } end
    if method == "textDocument/formatting" then
      params.options = { tabSize = 2, insertSpaces = true }
    end
    local reply, err = client:request_sync(method, params, budget(timeout or 1200), buf)
    assert(reply, err or "timeout")
    assert(not reply.err, vim.inspect(reply.err))
    assert(reply.result and reply.result ~= vim.NIL, "empty response")
    return reply.result
  end
  local ready = run("lua_ls.ready", function(name)
    assert(vim.env.BENCH_MODE ~= "clean", "no configured server")
    local start = now()
    assert(vim.wait(budget(2500), function()
      client = vim.lsp.get_clients({ bufnr = buf, name = "lua_ls" })[1]
      return client and client.initialized
    end, 5), "lua_ls not initialized")
    b.record("lua_ls.attach_wait", now() - start)
    assert(request("textDocument/hover", sqrt + 1, 1300).contents, "no hover")
    b.record(name, now() - start)
  end)
  if ready then
    sample("lsp.hover", function() request("textDocument/hover", sqrt + 1) end)
    run("lsp.index_wait", function(name)
      local start = now()
      assert(request("textDocument/documentSymbol", nil, 8000)[1], "no symbols")
      b.record(name, now() - start)
    end)
    sample("lsp.symbols", function() assert(request("textDocument/documentSymbol")[1], "no symbols") end)
    sample("lsp.completion", function()
      local result = request("textDocument/completion", sqrt + 2)
      assert((result.items or result)[1], "no candidates")
    end)
  end

  local ns = api.nvim_create_namespace("bench.language")
  local diagnostics = {}
  for i = 0, 499, 5 do
    diagnostics[#diagnostics + 1] = { lnum = i, col = 0, message = "Benchmark", severity = i % 4 + 1 }
  end
  api.nvim_win_set_cursor(0, { 1, 0 })
  sample("diagnostic.render", function()
    diag.set(ns, buf, diagnostics)
    vim.cmd.redraw()
  end)
  sample("diagnostic.float", function()
    local _, win = diag.open_float({ namespace = ns, scope = "line", focus = false })
    assert(win, "no float")
    vim.cmd.redraw()
    api.nvim_win_close(win, true)
  end)
  diag.reset(ns, buf)

  -- Pump real insert-mode input so queued completion keys run between polls.
  local prefix = "local value = math.sq"
  local sent, received
  local trace = api.nvim_create_autocmd("LspRequest", {
    buffer = buf,
    callback = function(ev)
      local req = ev.data.request
      if req.method ~= "textDocument/completion" then return end
      if req.type == "pending" then sent, received = now(), nil end
      if req.type == "complete" then received = now() end
    end,
  })
  local function complete(i)
    sent, received = nil, nil
    api.nvim_buf_set_lines(buf, 0, 1, false, { prefix:sub(1, -4) })
    api.nvim_win_set_cursor(0, { 1, #prefix - 4 })
    local start, shown, failure, done = now()
    local limit = start + budget(i == 1 and 2500 or 800)
    local function keys(s, mode)
      api.nvim_feedkeys(vim.keycode(s), mode or "n", false)
    end
    local function poll()
      if done then return end
      local ok, err = pcall(function()
        assert(now() < limit, shown and "accept timeout" or "menu timeout")
        if shown then
          if api.nvim_get_current_line():sub(1, #prefix + 2) == prefix .. "rt" then
            b.record("completion.accept", now() - shown)
            done = true
          end
          return
        end
        local blink = package.loaded["blink.cmp"]
        if blink and blink.is_visible() then
          local item = blink.get_items()[1]
          assert(item and item.label:match("^sqrt"), "unexpected Blink candidate")
          shown = now()
          blink.accept({ index = 1 })
        elseif vim.fn.pumvisible() == 1 then
          local info = vim.fn.complete_info({ "items", "selected" })
          assert(info.items[1].word:match("^sqrt"), "unexpected native candidate")
          shown = now()
          keys(info.selected == -1 and "<C-n><C-y>" or "<C-y>")
        end
        if shown then b.record(i == 1 and "completion.first_menu" or "completion.menu", shown - start) end
        if shown and i > 1 and sent and received then
          b.record("completion.before_request", sent - start)
          b.record("completion.request", received - sent)
          b.record("completion.after_response", shown - received)
        end
      end)
      if not ok then failure, done = err, true end
      if done then keys("<Esc>") else vim.defer_fn(poll, 5) end
    end
    vim.defer_fn(poll, 5)
    keys("A.sq", "nxt!")
    done = true
    assert(not failure and shown, failure or "insert interrupted")
  end
  run("completion.menu", function()
    assert(ready, "lua_ls unavailable")
    local stop = now() + 3500
    for i = 1, b.n do
      complete(i)
      if now() >= stop then break end
    end
  end)
  api.nvim_del_autocmd(trace)
  local function restore()
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modified = modified
    api.nvim_win_set_cursor(0, cursor)
  end
  if api.nvim_buf_get_lines(buf, 0, 1, false)[1] ~= lines[1] then restore() end
  if ready then
    sample("lsp.format_request", function() request("textDocument/formatting") end)
  end
  -- Same input and executable across configurations, without editor integration.
  local input = table.concat(lines, "\n") .. "\n"
  sample("format.stylua_stdin", function()
    local out = vim.system({ "stylua", "--stdin-filepath", "main.lua", "-" }, { stdin = input }):wait(budget(600))
    assert(out.code == 0 and #out.stdout > 0, "stylua failed")
  end)
  run("format.conform", function(name)
    local conform = require("conform")
    assert(conform.get_formatter_info("stylua", buf).available, "no stylua")
    for _ = 1, b.n do
      local start, failure = now()
      local ran = conform.format({ bufnr = buf, formatters = { "stylua" }, async = false,
        timeout_ms = budget(600) }, function(err) failure = err end)
      assert(ran and not failure, failure or "formatter skipped")
      b.record(name, now() - start)
      restore()
    end
  end)
  if not vim.deep_equal(lines, api.nvim_buf_get_lines(buf, 0, -1, false)) then restore() end
  api.nvim_win_set_cursor(0, cursor)
  if vim.env.BENCH_MODE == "nvim" then
    local tab = assert(vim.fn.maparg("<Tab>", "i", false, true).callback)
    local items = {}
    for i = 1, 1000 do items[i] = "candidate" .. i end
    local failure, checked
    vim.defer_fn(function()
      local ok, err = pcall(function()
        vim.fn.complete(1, items)
        assert(vim.fn.pumvisible() == 1 and tab() == "<C-n><C-y>", "unselected Tab")
        b.measure("completion.tab_1000", b.n, function() tab() end)
        vim.api.nvim_feedkeys(vim.keycode("<C-n>"), "n", false)
      end)
      if not ok then failure = err end
      vim.defer_fn(function()
        checked = vim.fn.pumvisible() == 1 and tab() == "<C-y>"
        api.nvim_feedkeys(vim.keycode("<C-e><Esc>"), "n", false)
      end, 5)
    end, 5)
    api.nvim_feedkeys("I", "nxt!", false)
    assert(checked, failure or "selected Tab")
  end
end
