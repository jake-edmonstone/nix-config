return function(b)
  local api, fn = vim.api, vim.fn
  local samples = vim.env.BENCH_NOTES and fn.glob(vim.env.BENCH_NOTES .. "/*.typ", false, true)
  if samples then assert(#samples >= 9, "need at least nine notes") end
  local function buffers(n, loaded)
    for i = 1, n - 1 do
      local name = "notes" .. i
      if fn.filereadable(name) == 0 then
        assert(vim.uv.fs_copyfile(samples and samples[i] or "paper.typ", name))
        fn.writefile({ "sequence" .. i }, name, "a")
      end
      local buf = fn.bufadd(name)
      vim.bo[buf].buflisted = true
      if loaded then fn.bufload(buf) end
    end
    vim.wait(200, function() return false end)
  end
  -- Time Ctrl-N through gathering the popup items, not LSP or typing delays.
  vim.b.minicompletion_disable = true
  api.nvim_buf_set_lines(0, 0, 1, false, { "seq" })
  local count, start, elapsed
  local function complete()
    start = vim.uv.hrtime()
    api.nvim_input("<C-n>")
    vim.defer_fn(function()
      elapsed = (vim.uv.hrtime() - start) / 1e6
      count = #fn.complete_info({ "items" }).items
      api.nvim_input("<C-e><Esc>")
    end, 1)
  end
  for _, loaded in ipairs({ false, true }) do
    local sizes = samples and { 1, 10, #samples + 1 } or { 1, 10, 30, 100 }
    for _, n in ipairs(sizes) do
      buffers(n, loaded)
      for _, source in ipairs({ ".,w,b,u", ".,w,b", ".,w", "." }) do
        vim.bo.complete = source
        local label = (loaded and "loaded" or "unloaded") .. n .. ":" .. source
        for _ = 1, math.min(b.n, 5) do
          count = nil
          vim.defer_fn(complete, 5)
          api.nvim_feedkeys("ggA", "nxt!", false)
          assert(count and count > 0 and fn.getline(1) == "seq", label)
          b.record(label, elapsed)
        end
        b.record(label .. ".matches", count)
      end
    end
    for i = 1, sizes[#sizes] - 1 do api.nvim_buf_delete(fn.bufnr("notes" .. i), { force = true }) end
  end
end
