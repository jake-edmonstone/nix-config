local api, uv = vim.api, vim.uv
local env = vim.env
local result = { metrics = {}, skipped = {} }
local b = { n = tonumber(env.BENCH_N) }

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
  if env.BENCH_SUITE ~= "startup" then
    dofile(env.BENCH_DIR .. "/bench_" .. env.BENCH_SUITE .. ".lua")(b)
  end
end

api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = function()
    vim.schedule(function()
      vim.cmd.redraw()
      api.nvim_ui_send("\27]777;bench-ready\7")
      vim.defer_fn(function()
        local ok, err = xpcall(run, debug.traceback)
        if not ok then result.error = err end
        result.version = vim.version().major .. "." .. vim.version().minor .. "." .. vim.version().patch
        result.theme = vim.g.colors_name
        result.messages = vim.fn.execute("messages"):sub(-1500)
        vim.fn.writefile({ vim.json.encode(result) }, env.BENCH_OUT)
        vim.cmd("qa!")
      end, env.BENCH_SUITE == "startup" and 5 or 120)
    end)
  end,
})
