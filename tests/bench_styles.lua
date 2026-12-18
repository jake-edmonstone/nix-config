-- Compare identical viewport positions in a real document, without editing it.
return function(b)
  local api, fn = vim.api, vim.fn
  local tokens = vim.lsp.semantic_tokens
  local buf = api.nvim_get_current_buf()
  assert(vim.bo.readonly and vim.bo.filetype == "typst")
  assert(vim.wait(8000, function()
    return #vim.lsp.get_clients({ bufnr = buf, name = "tinymist" }) > 0
  end, 50), "Tinymist did not attach")
  tokens.enable(true, { bufnr = buf })
  assert(vim.wait(8000, function()
    vim.cmd.redraw()
    for _, mark in ipairs(api.nvim_buf_get_extmarks(buf, -1, 0, -1, { type = "highlight", details = true })) do
      if tostring(mark[4].hl_group):match("^@lsp%.") then return true end
    end
    return false
  end, 50), "missing semantic highlighting")
  local function snapshot()
    vim.wait(150, function() return false end)
    vim.cmd.redraw()
    local cells = {}
    for line = fn.line("w0"), fn.line("w$") do
      local text = fn.getline(line)
      for col, char in text:gmatch("()([%z\1-\127\194-\244][\128-\191]*)") do
        if char:match("%S") then
          local p = fn.screenpos(0, line, col)
          if p.row > 0 and fn.screenstring(p.row, p.col) == char then
            cells[line .. ":" .. col] = { char, fn.screenattr(p.row, p.col) }
          end
        end
      end
    end
    return cells
  end
  local views, original, stable = {}, {}, {}
  for i = 0, 5 do
    local row = 1 + math.floor((fn.line("$") - 1) * i / 5)
    api.nvim_win_set_cursor(0, { row, 0 })
    vim.cmd("normal! zz")
    vim.cmd.redraw()
    original[i] = snapshot()
    stable[i] = snapshot()
    views[i] = fn.winsaveview()
  end
  tokens.enable(false, { bufnr = buf })
  local seen, changes, total = {}, {}, 0
  for i = 0, 5 do
    fn.winrestview(views[i])
    local after = snapshot()
    for pos, cell in pairs(after) do
      local old, check = original[i][pos], stable[i][pos]
      if not seen[pos] and old and check and old[2] == check[2] then
        seen[pos], total = true, total + 1
        if cell[2] ~= old[2] then changes[pos] = cell[1] end
      end
    end
  end
  b.result.document = fn.expand("%:t")
  b.result.changes = changes
  b.record("characters", total)
  b.record("changed", vim.tbl_count(changes))
end
