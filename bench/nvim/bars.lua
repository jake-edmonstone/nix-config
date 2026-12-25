return function(b)
  local api = vim.api
  local tab, status = vim.o.tabline, vim.o.statusline
  local format = MiniTabline.config.format
  local count = 1
  for _, n in ipairs({ 1, 10, 30, 100 }) do
    while count < n do
      count = count + 1
      local buf = api.nvim_create_buf(true, false)
      api.nvim_buf_set_name(buf, "chapter" .. count .. ".typ")
      vim.b[buf].tabline_badges = "  1"
    end
    vim.wait(100, function() return false end)
    for _, mode in ipairs({ "custom", "stock", "off" }) do
      MiniTabline.config.format = format
      if mode == "stock" then MiniTabline.config.format = nil end
      vim.o.tabline = mode == "stock" and "%!v:lua.MiniTabline.make_tabline_string()" or tab
      vim.o.showtabline = (mode == "off" or n == 1) and 0 or 2
      vim.cmd.redraw()
      if mode ~= "off" then
        b.measure(n .. "." .. mode, b.n, function()
          assert(api.nvim_eval_statusline(vim.o.tabline, { use_tabline = true }).width > 0)
        end)
      end
      b.measure(n .. "." .. mode .. ".redraw", b.n, function()
        vim.cmd.redrawtabline()
        vim.cmd.redraw()
      end)
    end
    b.measure(n .. ".status", b.n, function()
      assert(api.nvim_eval_statusline(status, {}).width > 0)
    end)
  end
end
