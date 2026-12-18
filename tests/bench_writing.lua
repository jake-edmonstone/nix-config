return function(b)
  local api, uv = vim.api, vim.uv
  local buf, ft = api.nvim_get_current_buf(), vim.bo.filetype
  local typ = ft == "typst"
  local server = typ and "tinymist" or "clangd"
  local function now() return uv.hrtime() / 1e6 end
  local function record(key, value) b.record(ft .. "." .. key, value) end
  local client
  assert(vim.wait(6000, function()
    client = vim.lsp.get_clients({ bufnr = buf, name = server })[1]
    return client and client.initialized
  end, 10), server .. " did not attach")
  local symbols = client:request_sync("textDocument/documentSymbol", {
    textDocument = vim.lsp.util.make_text_document_params(buf),
  }, 5000, buf)
  assert(symbols and symbols.result, server .. " did not return document symbols")
  local function pause(ms) vim.wait(ms, function() return false end, 20) end
  pause(500)
  local preview = vim.env.BENCH_PREVIEW
  local root = vim.fn.fnamemodify(vim.env.BENCH_OUT, ":r") .. ".preview"
  local function renderer()
    return tonumber(vim.fn.readfile(root .. "/renderer")[1])
  end
  if preview then
    vim.fn.mkdir(root, "p")
    assert(typ and vim.env.BENCH_BROWSER and (preview == "follow" or preview == "fixed"))
    local plugin = require("typst-preview")
    plugin.setup({
      debug = true,
      get_root = function() return vim.uv.cwd() end,
      open_cmd = "python -B " .. vim.fn.shellescape(vim.env.BENCH_DIR .. "/bench_preview.py") .. " %s",
      follow_cursor = preview == "follow",
      dependencies_bin = { tinymist = "tinymist", websocat = "websocat" },
    })
    vim.cmd.TypstPreview()
    assert(vim.wait(15000, function() return vim.fn.filereadable(root .. "/renderer") == 1 end, 50),
      "preview did not render")
    pause(500)
  end
  local variant = vim.env.BENCH_HIGHLIGHT
  if variant then
    -- Compare actual TUI attributes, excluding the gutter and statusline.
    local function snapshot()
      vim.cmd.redraw()
      local cells = {}
      for row = 2, vim.fn.winheight(0) - 1 do
        for col = vim.fn.getwininfo(api.nvim_get_current_win())[1].textoff + 1, vim.fn.winwidth(0) do
          if vim.fn.screenstring(row, col):match("%S") then
            cells[row * vim.o.columns + col - 1] = vim.fn.screenattr(row, col)
          end
        end
      end
      return cells
    end
    local before = snapshot()
    if variant == "tokens" then
      vim.lsp.semantic_tokens.enable(false, { bufnr = buf })
    elseif variant == "treesitter" then
      vim.treesitter.stop(buf)
    elseif variant == "injections" then
      vim.treesitter.stop(buf)
      vim.treesitter.query.set(ft, "injections", "")
      vim.treesitter.start(buf, ft)
    else
      assert(variant == "baseline")
    end
    pause(400)
    local after, changed = snapshot(), 0
    local chars = {}
    local positions = vim.tbl_keys(before)
    table.sort(positions)
    for _, pos in ipairs(positions) do
      if before[pos] ~= after[pos] then
        changed = changed + 1
        chars[#chars + 1] = vim.fn.screenstring(math.floor(pos / vim.o.columns), pos % vim.o.columns + 1)
      end
    end
    b.result.highlight_variant = variant
    b.result.changed_text = table.concat(chars)
    record("changed_cells", changed)
    record("sample_cells", vim.tbl_count(before))
  end
  record("initial_MiB", uv.resident_set_memory() / 1048576)

  if vim.env.BENCH_COMPLETION_DELAY then
    MiniCompletion.config.delay.completion = assert(tonumber(vim.env.BENCH_COMPLETION_DELAY))
    record("delay_ms", MiniCompletion.config.delay.completion)
  end
  local pending, phase, requests = {}, nil, 0
  local traffic = {}
  api.nvim_create_autocmd("LspRequest", {
    buffer = buf,
    callback = function(ev)
      local req, id = ev.data.request, ev.data.request_id
      if req.type == "pending" then traffic[req.method] = (traffic[req.method] or 0) + 1 end
      if req.method ~= "textDocument/completion" or ev.data.client_id ~= client.id then return end
      if req.type == "pending" then
        requests = requests + 1
        pending[id] = { name = phase, start = now() }
      elseif pending[id] then
        local request = pending[id]
        if request.name and req.type == "complete" then
          record(request.name .. ".request", now() - request.start)
        end
        pending[id] = nil
      end
    end,
  })

  -- Keep the input loop alive between keystrokes so completion and diagnostics run.
  local due
  api.nvim_create_autocmd({ "TextChangedI", "TextChangedP" }, {
    buffer = buf,
    callback = function()
      if not due then return end
      local target = due
      due = nil
      vim.cmd.redraw()
      record(phase .. ".key_redraw", now() - target)
    end,
  })
  local function type_line(name, row, prefix, text, suffix, menu)
    local original = vim.fn.getline(row)
    api.nvim_buf_set_lines(buf, row - 1, row, false, { prefix .. suffix })
    api.nvim_win_set_cursor(0, { row, #prefix })
    phase = name
    local i, finished, last = 0, false, nil
    local cpu_start = os.clock()
    local function step()
      if finished then return end
      if i < #text then
        if last then record(name .. ".timer_lag", math.max(0, now() - last - 80)) end
        i = i + 1
        last = now()
        due = last
        api.nvim_input(text:sub(i, i))
        vim.defer_fn(step, menu and i == #text and 5 or 80)
      elseif menu and vim.fn.pumvisible() == 0 and now() - last < 1000 then
        vim.defer_fn(step, 5)
      else
        if menu then
          local visible = vim.fn.pumvisible() == 1
          record(name .. ".visible_ratio", visible and 1 or 0)
          if visible then record(name .. ".menu", now() - last) end
        end
        finished = true
        api.nvim_input("<Esc>")
      end
    end
    vim.defer_fn(step, 30)
    api.nvim_feedkeys(suffix == "" and "A" or "i", "nxt!", false)
    assert(finished and vim.fn.getline(row) == prefix .. text .. suffix, "input interrupted: " .. name)
    if not menu then record(name .. ".cpu_ms_per_key", (os.clock() - cpu_start) * 1000 / #text) end
    phase, due = nil, nil
    api.nvim_buf_set_lines(buf, row - 1, row, false, { original })
  end

  local browser_start = preview and renderer()
  local cpu = os.clock()
  if typ then
    type_line("prose", 3, "A result ", "follows by induction on the positive integers.", "")
    type_line("math", 4, "$ ", "sum_(k=1)^n k = n (n+1) / 2", " $")
  else
    type_line("code", 4, "  ", "result += p.value * 2 + 1;", "")
  end
  record("typing_cpu_ms", (os.clock() - cpu) * 1000)
  record("typing_requests", requests)
  b.result.typing_traffic = vim.deepcopy(traffic)
  if preview then
    pause(300)
    record("renderer_task_ms", (renderer() - browser_start) * 1000)
    vim.fn.writefile({}, root .. "/stop")
    vim.cmd.TypstPreviewStop()
  end
  local before = requests
  for _ = 1, math.min(b.n, 10) do
    pause(140)
    if typ then
      type_line("complete", 5, "#re", "c", "()", true)
    else
      type_line("complete", 4, "  result += p.v", "a", ";", true)
    end
  end
  record("menu_requests", requests - before)
  pause(400)
  for _ = 1, b.n do
    local start = now()
    vim.cmd("normal! \4")
    vim.cmd.redraw()
    record("scroll", now() - start)
    pause(40)
  end
  pause(800)
  collectgarbage()
  record("final_MiB", uv.resident_set_memory() / 1048576)
  if variant then
    local indent = vim.bo.indentexpr
    for i = 1, b.n do
      local order = i % 2 == 0 and { "configured", "fallback" } or { "fallback", "configured" }
      for _, kind in ipairs(order) do
        vim.bo.indentexpr = kind == "configured" and indent or ""
        local row = typ and 6 * i + 3 or 7 * i + 2
        api.nvim_win_set_cursor(0, { row, 0 })
        vim.cmd.redraw()
        local start = now()
        vim.cmd("normal! ox")
        vim.cmd.redraw()
        record(kind .. ".newline", now() - start)
        record(kind .. ".spaces", vim.fn.indent(row + 1))
        api.nvim_buf_set_lines(buf, row, row + 1, false, {})
      end
    end
    vim.bo.indentexpr = indent
  end
end
