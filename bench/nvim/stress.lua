-- Compare synchronous redraw work with one feature disabled at a time.
return function(b)
  local api = vim.api
  local ft = vim.bo.filetype
  local block = ({
    cpp = { "void test() {", "  if (true) {", "    while (true) {", "    }", "  }", "}" },
    lua = { "local function test()", "  if true then", "    while true do", "    end", "  end", "end" },
    typst = { "= Section", "== Nested", "#block[", "]", "", "" },
    markdown = { "# Section", "## Nested", "~~~lua", "~~~", "", "" },
  })[ft]
  local lines = {}
  for i = 1, 50 do
    vim.list_extend(lines, block, 1, 3)
    for _ = 1, 40 do
      lines[#lines + 1] = "      print(" .. string.rep("(1 + 2) + ", 18) .. "3);"
    end
    vim.list_extend(lines, block, 4)
  end
  api.nvim_buf_set_lines(0, 0, -1, false, lines)
  local context = package.loaded["treesitter-context"]
  local function settle(ms)
    vim.wait(ms, function() return false end, 25)
  end
  local function sample(label)
    api.nvim_win_set_cursor(0, { 1, 0 })
    vim.cmd.redraw()
    settle(150)
    local function measure(action, fn)
      b.measure(ft .. "." .. label .. "." .. action, b.n, function(i)
        fn(i)
        vim.cmd.redraw()
      end)
    end
    measure("scroll", function() vim.cmd("normal! \4") end)
    measure("paren", function(i)
      api.nvim_win_set_cursor(0, { 4 + i % 40, 11 })
      api.nvim_exec_autocmds("CursorMoved", {})
    end)
    collectgarbage()
    b.record(ft .. "." .. label .. ".rss_MiB", vim.uv.resident_set_memory() / 1048576)
  end
  settle(1200)
  sample("base")
  for _, opt in ipairs({ "wrap", "cursorline" }) do
    if vim.wo[opt] then
      vim.wo[opt] = false
      sample("no_" .. opt)
      vim.wo[opt] = true
    end
  end
  if vim.fn.exists(":NoMatchParen") == 2 then
    vim.cmd.NoMatchParen()
    sample("no_matchparen")
    vim.cmd.DoMatchParen()
  end
  if context and context.enabled() then
    context.disable()
    sample("no_context")
    context.enable()
  end
  sample("repeat")
  settle(1000)
  local cpu = os.clock()
  settle(2000)
  b.record(ft .. ".idle_cpu_ms_per_2s", (os.clock() - cpu) * 1000)
end
