local api, uv = vim.api, vim.uv
local env = vim.env
local result = { metrics = {}, skipped = {} }
local b = { n = tonumber(env.BENCH_N), result = result }
local profile = env.BENCH_PROFILE == "1"
local start = uv.hrtime()
if env.BENCH_PROBE == "pairs" then
  api.nvim_create_autocmd("InsertEnter", {
    once = true,
    callback = function()
      local sec, usec = uv.gettimeofday()
      result.insert_us = sec * 1e6 + usec
    end,
  })
end
if profile then
  local sec, usec = uv.gettimeofday()
  result.phases = { launch_to_cmd = (sec * 1e6 + usec - tonumber(env.BENCH_START)) / 1000 }
end

function b.record(name, value)
  local values = result.metrics[name] or {}
  values[#values + 1] = value
  result.metrics[name] = values
end

function b.skip(name, why)
  result.skipped[name] = tostring(why)
end

function b.measure(name, count, fn)
  for i = 1, count do
    local start = uv.hrtime()
    fn(i)
    b.record(name, (uv.hrtime() - start) / 1e6)
  end
end

local function run()
  vim.o.clipboard = ""
  if env.BENCH_PROBE then
    local probe = env.BENCH_PROBE
    local ok = probe == "pairs" and api.nvim_get_current_line() == "()"
    for _, win in ipairs(api.nvim_list_wins()) do
      local buf = api.nvim_win_get_buf(win)
      if (probe == "files" and vim.bo[buf].filetype == "minifiles")
        or (probe == "clue" and api.nvim_buf_get_name(buf):match("^miniclue://")) then
        ok = true
      end
    end
    b.record("ready." .. probe .. "." .. env.BENCH_DELAY, ok and 1 or 0)
    api.nvim_input("<Esc>")
  elseif env.BENCH_SUITE ~= "startup" then
    dofile(env.BENCH_DIR .. "/bench_" .. env.BENCH_SUITE .. ".lua")(b)
  end
end

api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = function()
    local entered = uv.hrtime()
    vim.schedule(function()
      vim.cmd.redraw()
      if profile then
        result.phases.cmd_to_enter = (entered - start) / 1e6
        result.phases.enter_to_redraw = (uv.hrtime() - entered) / 1e6
      end
      if env.BENCH_LOCAL == "1" then
        local s, us = uv.gettimeofday()
        b.record("redraw", (s * 1e6 + us - tonumber(env.BENCH_START)) / 1000)
        result.terminal = env.TERM_PROGRAM
        result.resume = vim.fn.exists("#RexResume") == 1
        result.dimensions = { vim.o.columns, vim.o.lines }
      else
        api.nvim_ui_send("\27]777;bench-ready\7")
      end
      local task = coroutine.create(run)
      local function step()
        local ok, value = coroutine.resume(task)
        if not ok then
          result.error = debug.traceback(task, tostring(value))
        elseif coroutine.status(task) ~= "dead" then
          vim.defer_fn(step, value)
          return
        end
        result.version = vim.version().major .. "." .. vim.version().minor .. "." .. vim.version().patch
        result.theme = vim.g.colors_name
        result.messages = vim.fn.execute("messages"):sub(-1500)
        vim.fn.writefile({ vim.json.encode(result) }, env.BENCH_OUT)
        vim.cmd("qa!")
      end
      vim.defer_fn(step, env.BENCH_PROBE and tonumber(env.BENCH_DELAY) + 600 or env.BENCH_SUITE == "startup" and 5 or 120)
    end)
  end,
})
