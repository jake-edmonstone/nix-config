-- Run in a fresh process: query.get caches both lookups and compilation.
return function(b)
  local ts = vim.treesitter
  local seen = {}
  for _, path in ipairs(vim.api.nvim_get_runtime_file("parser/*", true)) do
    local lang = vim.fn.fnamemodify(path, ":t:r")
    if not seen[lang] and path:match("%.so$") then
      seen[lang] = true
      local ok, err = pcall(function()
        b.measure(lang .. ".load", 1, function() assert(ts.language.add(lang)) end)
        for _, kind in ipairs({ "highlights", "injections", "indents", "textobjects", "context" }) do
          if #ts.query.get_files(lang, kind) > 0 then
            b.measure(lang .. "." .. kind, 1, function() assert(ts.query.get(lang, kind)) end)
            b.measure("cached", 1, function() assert(ts.query.get(lang, kind)) end)
          end
        end
      end)
      if not ok then b.skip(lang, err) end
    end
  end
  assert(next(seen), "no native parsers found")
end
