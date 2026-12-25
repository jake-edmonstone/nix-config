local function verify()
  assert(vim.v.progpath == vim.env.out .. "/libexec/bin/nvim", vim.v.progpath)
  local ffi = require("ffi")
  ffi.cdef("unsigned nvim_ts_cache_hits(void);")
  local hits = ffi.C.nvim_ts_cache_hits
  for _, row in ipairs(vim.fn.readfile(vim.env.WORK .. "/manifest")) do
    local lang, kind = row:match("^([^ ]+) [^ ]+ [^.]+%.(.+)$")
    local before = hits()
    assert(vim.treesitter.query.get(lang, kind), row)
    assert(hits() > before, "No cache hit: " .. row)
  end
end

local ok, err = pcall(verify)
if not ok then
  print(err)
  vim.cmd.cquit()
end
