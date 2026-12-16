local M = {}

local api = vim.api

--- Context providers — each returns a string or nil.
--- Output uses Claude Code's @file#Lstart-end mention syntax (per VS Code extension docs).

--- Returns the relative path of the current buffer, or nil for unnamed/special buffers.
local function buf_path()
  if vim.bo.buftype ~= "" then return nil end
  local name = api.nvim_buf_get_name(0)
  if name == "" then return nil end
  return vim.fn.fnamemodify(name, ":.")
end

local function selection_lines()
  local mode = api.nvim_get_mode().mode
  local s, e
  if mode:match("[vV\22]") then
    s = vim.fn.getpos("v")[2]
    e = vim.fn.getpos(".")[2]
  else
    s = vim.fn.getpos("'<")[2]
    e = vim.fn.getpos("'>")[2]
  end
  if s == 0 or e == 0 then return nil end
  return math.min(s, e), math.max(s, e)
end

M.contexts = {
  ["@buffer"] = function()
    local path = buf_path()
    if not path then return nil end
    return "@" .. path
  end,
  ["@cursor"] = function()
    local path = buf_path()
    if not path then return nil end
    local line = api.nvim_win_get_cursor(0)[1]
    return string.format("@%s#L%d", path, line)
  end,
  ["@selection"] = function()
    local path = buf_path()
    if not path then return nil end
    local s, e = selection_lines()
    if not s then return nil end
    return string.format("@%s#L%d-%d", path, s, e)
  end,
  ["@diagnostic"] = function()
    local path = buf_path()
    if not path then return nil end
    local lnum = api.nvim_win_get_cursor(0)[1] - 1
    local diags = vim.diagnostic.get(0, { lnum = lnum })
    if #diags == 0 then return nil end
    local parts = {}
    for _, d in ipairs(diags) do
      parts[#parts + 1] = string.format("@%s#L%d: %s", path, d.lnum + 1, d.message:gsub("%s+", " "))
    end
    return table.concat(parts, "; ")
  end,
  ["@diagnostics"] = function()
    local path = buf_path()
    if not path then return nil end
    local diags = vim.diagnostic.get(0)
    if #diags == 0 then return nil end
    local parts = {}
    for _, d in ipairs(diags) do
      parts[#parts + 1] = string.format("@%s#L%d: %s", path, d.lnum + 1, d.message:gsub("%s+", " "))
    end
    return table.concat(parts, "\n")
  end,
  -- @diff is resolved ASYNCHRONOUSLY in inject() below — git diff can take
  -- seconds on slow/large repos and a synchronous :wait() blocks the editor.
  -- Keep a stub here so placeholder_names includes "@diff" for highlighting.
  ["@diff"] = function() return nil end,
}

-- Computed once — contexts is static
local placeholder_names = vim.tbl_keys(M.contexts)
table.sort(placeholder_names, function(a, b) return #a > #b end)

local placeholder_ns = api.nvim_create_namespace("prompt_placeholders")

local function screen_row(win, lnum, col)
  if not api.nvim_win_is_valid(win) or type(lnum) ~= "number" then return nil end
  local buf = api.nvim_win_get_buf(win)
  if lnum < 1 or lnum > api.nvim_buf_line_count(buf) then return nil end

  local ok, pos = pcall(vim.fn.screenpos, win, lnum, col or 1)
  if not ok or pos.row == 0 then return nil end
  return pos.row
end

-- Highlight groups — nvim_set_hl is idempotent, no need for hlexists guard
local palette = vim.g.theme
local hl = "PromptFloat"
local hl_border = "PromptFloatBorder"
local hl_title = "PromptFloatTitle"
local hl_placeholder = "PromptFloatPlaceholder"
api.nvim_set_hl(0, hl, { bg = palette.background })
api.nvim_set_hl(0, hl_border, { fg = palette.purple, bg = palette.background })
api.nvim_set_hl(0, hl_title, { fg = palette.background, bg = palette.purple, bold = true })
api.nvim_set_hl(0, hl_placeholder, { fg = palette.purple, bold = true })

local placeholder_pattern = "@[%w_]+"

--- Replace original tokens only, leaving inserted context untouched.
--- Invokes cb(result) when done. Asynchronous because @diff shells out to git,
--- which can take multiple seconds on large repos; we don't want to freeze the
--- editor on `:wait()`. All other placeholders resolve synchronously.
local function inject(prompt, source_win, cb)
  if not api.nvim_win_is_valid(source_win) then
    vim.notify("Prompt source window no longer exists", vim.log.levels.WARN)
    return
  end
  api.nvim_set_current_win(source_win)
  local source_name = api.nvim_buf_get_name(api.nvim_win_get_buf(source_win))
  local git_cwd = source_name ~= "" and vim.fs.dirname(source_name) or nil
  local failed = {}

  local requested, values = {}, {}
  for key in prompt:gmatch(placeholder_pattern) do requested[key] = true end

  -- Resolve synchronous placeholders first. @diff is handled below.
  for _, key in ipairs(placeholder_names) do
    if key ~= "@diff" and requested[key] then
      local val = M.contexts[key]()
      if val then
        values[key] = val
      else
        failed[#failed + 1] = key
      end
    end
  end

  local function finalize()
    if #failed > 0 then
      vim.notify("Could not resolve: " .. table.concat(failed, ", "), vim.log.levels.WARN)
    end
    cb((prompt:gsub(placeholder_pattern, values)))
  end

  if requested["@diff"] then
    vim.system({ "git", "--no-pager", "diff" }, { text = true, cwd = git_cwd }, function(obj)
      vim.schedule(function()
        if obj.code == 0 and obj.stdout and obj.stdout ~= "" then
          values["@diff"] = obj.stdout
        else
          failed[#failed + 1] = "@diff"
        end
        finalize()
      end)
    end)
  else
    finalize()
  end
end

local prompts = {
  { name = "explain", desc = "Explain code near cursor", prompt = "Explain @cursor and its context" },
  { name = "document", desc = "Document selection", prompt = "Add documentation comments for @selection" },
  { name = "fix", desc = "Fix diagnostics", prompt = "Fix these @diagnostics" },
  { name = "fix_line", desc = "Fix line diagnostic", prompt = "Fix this @diagnostic" },
  { name = "optimize", desc = "Optimize selection", prompt = "Optimize @selection for performance and readability" },
  { name = "review", desc = "Review buffer", prompt = "Review @buffer for correctness and readability" },
}

--- Open a floating prompt window with wrapping support.
---@param default? string Text to prefill
function M.ask(default)
  local source_win = api.nvim_get_current_win()

  -- figure out where the context lines are on screen so we don't cover them
  local editor_h = vim.o.lines - vim.o.cmdheight
  local cursor = api.nvim_win_get_cursor(source_win)
  local cursor_screen = screen_row(source_win, cursor[1], cursor[2] + 1) or math.floor(editor_h * 0.5)
  local sel_start, sel_end = cursor_screen, cursor_screen
  local uses_selection = default and default:find("@selection", 1, true) ~= nil
  if uses_selection then
    local vstart, vend = selection_lines()
    if vstart then
      local end_line = api.nvim_buf_get_lines(api.nvim_win_get_buf(source_win), vend - 1, vend, false)[1] or ""
      local sp_s = screen_row(source_win, vstart)
      local sp_e = screen_row(source_win, vend, math.max(1, #end_line))
      if sp_s then sel_start = sp_s end
      if sp_e then sel_end = sp_e end
    end
  end

  local gap = 1
  local border_height = 2
  local global_max_height = math.max(1, math.floor(vim.o.lines * 0.4))
  local space_below = editor_h - sel_end
  local space_above = sel_start - 1
  local capacity_below = space_below - gap - border_height
  local capacity_above = space_above - gap - border_height
  local side
  local max_height
  if math.max(capacity_below, capacity_above) >= 1 then
    side = capacity_below >= capacity_above and "below" or "above"
    local capacity = side == "below" and capacity_below or capacity_above
    max_height = math.min(global_max_height, capacity)
  else
    side = "center"
    max_height = global_max_height
  end

  local buf = api.nvim_create_buf(false, true)
  local width = math.max(1, math.floor(vim.o.columns * 0.5))
  local float_col = math.floor((vim.o.columns - width) / 2)
  local function float_row(height)
    if side == "below" then return sel_end + gap end
    if side == "above" then return sel_start - gap - height - border_height end
    return math.max(0, math.floor((editor_h - height - border_height) / 2))
  end
  local win = api.nvim_open_win(buf, true, {
    relative = "editor",
    row = float_row(1),
    col = float_col,
    width = width,
    height = 1,
    border = "rounded",
    title = " 󰭻 Prompt ",
    title_pos = "center",
  })

  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  vim.wo[win].scrolloff = 0
  vim.wo[win].winhl = "Normal:" .. hl .. ",FloatBorder:" .. hl_border .. ",FloatTitle:" .. hl_title
  vim.bo[buf].buftype = "nofile"
  vim.b[buf].minicompletion_disable = true
  vim.bo[buf].filetype = "prompt"
  -- Native completion can emit TextChangedI again after the menu closes.
  local completed_tick
  api.nvim_create_autocmd("CompleteDone", {
    buffer = buf,
    callback = function() completed_tick = api.nvim_buf_get_changedtick(buf) end,
  })
  api.nvim_create_autocmd("TextChangedI", {
    buffer = buf,
    callback = function()
      if completed_tick == api.nvim_buf_get_changedtick(buf) then return end
      local prefix = api.nvim_get_current_line():sub(1, vim.fn.col(".") - 1):match("@[%w_]*$")
      if not prefix then return end
      local items = vim.tbl_filter(function(name) return vim.startswith(name, prefix) end, placeholder_names)
      if #items > 0 then vim.fn.complete(vim.fn.col(".") - #prefix, items) end
    end,
  })

  if default then
    api.nvim_buf_set_lines(buf, 0, -1, false, { default })
    api.nvim_win_set_cursor(win, { 1, #default })
  end

  local function resize()
    if not api.nvim_win_is_valid(win) then return end
    local h = api.nvim_win_text_height(win, {}).all
    -- In insert mode the cursor sits past the last char and may wrap to
    -- the next visual row, which text_height doesn't count.
    local mode = api.nvim_get_mode().mode
    if mode == "i" or mode == "R" then
      local cursor_row = api.nvim_win_get_cursor(win)[1]
      local line = api.nvim_buf_get_lines(buf, cursor_row - 1, cursor_row, false)[1] or ""
      if #line > 0 then
        local sp_last = vim.fn.screenpos(win, cursor_row, #line)
        local sp_past = vim.fn.screenpos(win, cursor_row, #line + 1)
        if sp_past.row > sp_last.row then
          h = h + 1
        end
      end
    end
    local height = math.max(1, math.min(h, max_height))
    api.nvim_win_set_height(win, height)
    api.nvim_win_set_config(win, {
      relative = "editor",
      row = float_row(height),
      col = float_col,
    })
    if h <= max_height then
      -- Growing a smooth-scrolled window does not clear the wrapped-line
      -- offset that Neovim set while the window was shorter.
      api.nvim_win_call(win, function()
        vim.fn.winrestview({ topline = 1, skipcol = 0 })
      end)
    end
  end

  local function highlight()
    if not api.nvim_buf_is_valid(buf) then return end
    api.nvim_buf_clear_namespace(buf, placeholder_ns, 0, -1)
    local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
    for i, line in ipairs(lines) do
      for s, name, e in line:gmatch("()(" .. placeholder_pattern .. ")()") do
        if M.contexts[name] then
          api.nvim_buf_set_extmark(buf, placeholder_ns, i - 1, s - 1, {
            end_col = e - 1,
            hl_group = hl_placeholder,
          })
        end
      end
    end
  end

  -- Initial layout and highlighting for prefilled text.
  resize()
  highlight()

  local group = api.nvim_create_augroup("PromptFloat_" .. buf, { clear = true })
  local cleaned = false
  local function delete_buffer()
    if api.nvim_buf_is_valid(buf) then pcall(api.nvim_buf_delete, buf, { force = true }) end
  end

  local function close()
    if cleaned then return end
    cleaned = true
    pcall(api.nvim_del_augroup_by_id, group)
    if api.nvim_win_is_valid(win) then pcall(api.nvim_win_close, win, true) end
    delete_buffer()
  end

  api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "TextChangedP" }, {
    group = group,
    buffer = buf,
    callback = function()
      resize()
      highlight()
    end,
  })

  api.nvim_create_autocmd("WinClosed", {
    group = group,
    pattern = tostring(win),
    once = true,
    callback = function()
      if cleaned then return end
      cleaned = true
      pcall(api.nvim_del_augroup_by_id, group)
      vim.schedule(delete_buffer)
    end,
  })

  vim.cmd.startinsert({ bang = true })
  vim.schedule(resize)

  local function submit()
    local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
    local text = table.concat(lines, "\n")
    close()
    if not text:find("%S") then return end
    inject(text, source_win, function(result)
      vim.fn.setreg("+", result)
      vim.notify("Prompt copied to clipboard", vim.log.levels.INFO)
    end)
  end

  local kopts = { buf = buf, silent = true }
  vim.keymap.set("i", "<CR>", function()
    if vim.fn.pumvisible() == 1 then return "<C-y>" end
    vim.schedule(submit)
    return ""
  end, { buf = buf, expr = true })
  vim.keymap.set("n", "<CR>", submit, kopts)
  vim.keymap.set("n", "q", close, kopts)
  vim.keymap.set("n", "<Esc>", close, kopts)
end

--- Select from predefined prompts, or use one directly by name.
---@param name? string
function M.select_prompt(name)
  local source_win = api.nvim_get_current_win()

  local function apply(prompt_text)
    inject(prompt_text, source_win, function(result)
      vim.fn.setreg("+", result)
      vim.notify("Prompt copied to clipboard", vim.log.levels.INFO)
    end)
  end

  if name then
    for _, p in ipairs(prompts) do
      if p.name == name then
        apply(p.prompt)
        return
      end
    end
    vim.notify("Prompt '" .. name .. "' not found", vim.log.levels.WARN)
    return
  end

  local is_visual = api.nvim_get_mode().mode:match("[vV\22]")
  local filtered = vim.tbl_filter(function(p)
    local uses_sel = p.prompt:find("@selection", 1, true)
    return (is_visual and uses_sel) or (not is_visual and not uses_sel)
  end, prompts)

  vim.ui.select(filtered, {
    prompt = "Select prompt: ",
    format_item = function(item) return item.desc end,
  }, function(choice)
    if choice then apply(choice.prompt) end
  end)
end

return M
