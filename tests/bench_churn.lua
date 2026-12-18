return function(b)
  local api = vim.api
  local original, ft = api.nvim_get_current_buf(), vim.bo.filetype
  -- Return to the normal event loop so one-shot SafeState callbacks run.
  local function settle(ms) coroutine.yield(ms) end
  local function attached()
    return #vim.lsp.get_clients({ bufnr = 0 }) > 0
  end
  local requests = {}
  api.nvim_create_autocmd("LspRequest", {
    callback = function(ev)
      local req = ev.data.request
      if req.type == "pending" then requests[req.method] = (requests[req.method] or 0) + 1 end
    end,
  })
  assert(vim.wait(6000, attached, 10))
  settle(700)
  local initial = {}
  local function checkpoint(n)
    collectgarbage()
    local key = ft .. "." .. n .. "."
    b.record(key .. "heap_MiB", collectgarbage("count") / 1024)
    b.record(key .. "rss_MiB", vim.uv.resident_set_memory() / 1048576)
    b.record(key .. "clients", #vim.lsp.get_clients())
    b.record(key .. "buffers", #api.nvim_list_bufs())
    b.record(key .. "autocmds", #api.nvim_get_autocmds({}))
    local changes = {}
    for _, a in ipairs(api.nvim_get_autocmds({})) do
      local src = type(a.callback) == "function" and debug.getinfo(a.callback, "S")
      local name = table.concat({ a.group_name or "", a.event, a.desc or a.command or "",
        src and src.short_src or "", src and src.linedefined or "" }, " ")
      changes[name] = (changes[name] or 0) + 1
    end
    if n == 0 then initial = changes end
    if n == b.n * 2 then
      b.result.growth = {}
      for name, count in pairs(changes) do
        local delta = count - (initial[name] or 0)
        if delta > 0 then b.result.growth[name] = delta end
      end
    end
  end
  local files = {}
  for i = 1, 5 do
    files[i] = "sample" .. i .. "." .. vim.fn.expand("%:e")
    assert(vim.uv.fs_copyfile(api.nvim_buf_get_name(original), files[i]))
  end
  checkpoint(0)
  requests = {}
  for i = 1, b.n * 2 do
    vim.cmd.edit(files[1 + (i - 1) % #files])
    assert(vim.wait(2000, attached, 10))
    local buf = api.nvim_get_current_buf()
    local row = ft == "typst" and 3 or 4
    api.nvim_win_set_cursor(0, { row, 0 })
    vim.cmd("normal! A ")
    vim.cmd.redraw()
    settle(180)
    api.nvim_set_current_buf(original)
    api.nvim_buf_delete(buf, { force = true })
    vim.cmd.redraw()
    if i % 10 == 0 then
      settle(300)
      checkpoint(i)
    end
  end
  b.result.requests = requests
end
