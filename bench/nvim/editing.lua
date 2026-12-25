return function(b)
  local api, uv = vim.api, vim.uv
  local function keys(s)
    api.nvim_feedkeys(vim.keycode(s), "nxt", false)
    vim.cmd.redraw()
  end
  local function memory(stage)
    collectgarbage()
    b.record(stage .. ".rss_MiB", uv.resident_set_memory() / 1048576)
    b.record(stage .. ".lua_KiB", collectgarbage("count"))
    b.record(stage .. ".buffers_count", #api.nvim_list_bufs())
  end
  local function idle(stage)
    local cpu = os.clock()
    vim.wait(500, function() return false end, 50)
    b.record(stage .. ".cpu_ms_per_half_second", (os.clock() - cpu) * 1000)
    memory(stage)
  end
  idle("initial")
  b.measure("edit.type_undo", b.n, function() keys("I-- test<Esc>u") end)
  b.measure("edit.scroll", b.n, function(i) keys(i % 2 == 1 and "<C-d>" or "<C-u>") end)
  b.measure("edit.split_close", b.n, function()
    vim.cmd.vsplit()
    vim.cmd.redraw()
    vim.cmd.close()
    vim.cmd.redraw()
  end)
  idle("after_edits")
  if vim.fn.has("nvim-0.13") == 1 then
    b.measure("edit.multicursor", b.n, function()
      keys("gg01Qj1QjiBENCH<Esc>")
      for _, line in ipairs(api.nvim_buf_get_lines(0, 0, 3, false)) do
        assert(line:match("^BENCH"), line)
      end
      keys("gg2Qj2Qu")
    end)
  end
  local original = api.nvim_get_current_buf()
  for _, size in ipairs({ 10000, 100000 }) do
    local buf = api.nvim_create_buf(true, true)
    local lines = {}
    for i = 1, size do lines[i] = "local example = 42 -- " .. i end
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    api.nvim_set_current_buf(buf)
    vim.bo.filetype = "lua"
    vim.cmd.redraw()
    b.measure("scroll." .. size, b.n, function() keys("<C-d>") end)
    b.measure("insert_undo." .. size, b.n, function() keys("A test<Esc>u") end)
    api.nvim_set_current_buf(original)
    api.nvim_buf_delete(buf, { force = true })
  end
  for _, count in ipairs({ 1, 5, 25, 100 }) do
    while #vim.fn.getbufinfo({ buflisted = 1 }) < count do
      local buf = api.nvim_create_buf(true, false)
      api.nvim_buf_set_name(buf, "sample" .. buf .. ".lua")
    end
    vim.wait(50, function() return false end)
    for _, key in ipairs({ "tabline", "statusline" }) do
      local fmt = vim.o[key]
      if fmt ~= "" then
        b.measure(key .. "." .. count, b.n, function()
          api.nvim_eval_statusline(fmt, { use_tabline = key == "tabline" })
        end)
      else
        b.skip(key, "no custom format")
      end
    end
  end
  memory("many_buffers")
end
