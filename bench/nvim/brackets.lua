return function(b)
  local api = vim.api
  local positions = {}
  for i, line in ipairs(api.nvim_buf_get_lines(0, 0, -1, false)) do
    for col in line:gmatch("()[%[%]{}()]") do
      positions[#positions + 1] = { i, col - 1 }
    end
  end
  assert(#positions > 1 and vim.bo.readonly)
  vim.wait(1000, function() return false end)
  b.result.document = vim.fn.expand("%:t")
  local n = math.min(#positions, b.n * 4)
  local modes = { "native", "off", "repeat" }
  if vim.env.BENCH_MATCHPAREN then table.insert(modes, "plugin") end
  for _, mode in ipairs(modes) do
    if mode == "plugin" then
      vim.opt.rtp:prepend(vim.env.BENCH_MATCHPAREN)
      require("matchparen").setup()
    end
    if mode == "off" then vim.cmd.NoMatchParen() end
    if mode == "repeat" then vim.cmd.DoMatchParen() end
    b.measure(vim.bo.filetype .. "." .. mode, n, function(i)
      local row, col = unpack(positions[math.floor((i - 1) * #positions / n) + 1])
      api.nvim_win_set_cursor(0, { row, col })
      vim.cmd.redraw()
      local t = vim.uv.hrtime()
      api.nvim_exec_autocmds("CursorMoved", {})
      vim.cmd.redraw()
      b.record(vim.bo.filetype .. "." .. mode .. ".event", (vim.uv.hrtime() - t) / 1e6)
    end)
  end
end
