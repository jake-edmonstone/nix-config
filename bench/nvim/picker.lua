-- One empty editor per language: opening a source file would prime its query.
return function(b)
  if vim.env.BENCH_MODE == "clean" then return b.skip("picker", "plugin unavailable") end
  local api, now = vim.api, vim.uv.hrtime
  local pick = require("mini.pick")
  local show = require("util.pick").locations()
  local case = vim.env.BENCH_PICKER
  local langs = case == "mixed" and { "lua", "cpp", "typst" } or { case }
  local code = { lua = "local value = ", cpp = "int value = ", typst = "#let value = " }
  local items = {}
  for _, tag in ipairs({ "initial", "first", "second", "plain" }) do
    for i = 1, 100 do
      local lang = langs[(i - 1) % #langs + 1]
      local ext = lang == "typst" and "typ" or lang
      if tag == "initial" then ext = "unknown" end
      local path = tag .. "." .. ext
      items[#items + 1] = table.concat({ path, i, 1, code[lang] .. (#items + 1) .. ";" }, "\0")
    end
  end

  local function record(name, ms) b.record("picker." .. case .. "." .. name, ms) end
  local ts, get = vim.treesitter, vim.treesitter.query.get
  local legacy = require("config.treesitter")
  if type(legacy) ~= "table" then legacy = {} end
  local seen = {}
  -- Measure the first lookup inside rendering, not in a separate warm-up.
  ts.query.get = function(lang, kind, ...)
    if kind ~= "highlights" or seen[lang] or not vim.tbl_contains(langs, lang) then
      return get(lang, kind, ...)
    end
    seen[lang] = true
    local start = now()
    local result = get(lang, kind, ...)
    record("query." .. lang, (now() - start) / 1e6)
    return result
  end

  local steps = { { "initial", "" }, { "first", "cold" }, { "second", "warm" },
    { "second.", "cached" }, { "plain", "plain" } }
  local index, start, failure = 1, nil, nil
  local function render(buf, rows, query)
    local step = steps[index]
    if not step or not rows[1] or not vim.startswith(rows[1], step[1])
      or (index > 1 and table.concat(query) ~= step[1]) then
      return pick.default_show(buf, rows, query)
    end
    local phase = step[2]
    if phase == "plain" then
      api.nvim_buf_clear_namespace(buf, api.nvim_create_namespace("picker_syntax"), 0, -1)
      api.nvim_buf_clear_namespace(buf, api.nvim_create_namespace("picker_labels"), 0, -1)
      pick.default_show(buf, rows, query, { show_icons = true })
    else
      show(buf, rows, query)
    end
    if not start and index > 1 then return end
    vim.cmd.redraw()
    if start then record("filter." .. phase, (now() - start) / 1e6) end
    start = nil
    local marks = api.nvim_buf_get_extmarks(buf, api.nvim_create_namespace("picker_syntax"), 0, -1, { details = true })
    if phase ~= "" and phase ~= "plain" then
      local found = {}
      for _, m in ipairs(marks) do found[m[4].hl_group:match("%.([%w_]+)$")] = true end
      for _, lang in ipairs(langs) do
        local expected = phase ~= "cold" or not legacy.is_warm
        if (found[lang] == true) ~= expected then failure = phase .. ": unexpected highlights for " .. lang end
      end
    end
    index = index + 1
    vim.schedule(function()
      if failure or not steps[index] then return pick.stop() end
      -- Before 2b50027 cold rows intentionally had no syntax. Prime both
      -- revisions before comparing fresh snippets with a warm parser.
      if phase == "cold" then
        ts.query.get = get
        for _, lang in ipairs(langs) do
          get(lang, "highlights")
          if legacy.mark_warm then legacy.mark_warm(lang) end
        end
      end
      local q = vim.split(steps[index][1], "", { plain = true })
      start = now()
      pick.set_picker_query(q)
    end)
  end
  local timer = vim.defer_fn(function() failure = "picker timeout"; pick.stop() end, 2000)
  pick.start({ source = { items = items, show = render } })
  timer:stop()
  ts.query.get = get
  assert(not failure and index > #steps, failure or "incomplete picker run")
end
