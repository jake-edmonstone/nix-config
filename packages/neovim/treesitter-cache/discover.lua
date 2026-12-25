local api = vim.api
local function write(path, lines)
  assert(vim.fn.writefile(lines, path, "b") == 0)
end
local function run()
  local root = assert(vim.env.WORK)
  write(root .. "/executable", { vim.v.progpath })
  local kinds = {}
  for _, path in ipairs(api.nvim_get_runtime_file("queries/*/*.scm", true)) do
    local kind = vim.fn.fnamemodify(path, ":t:r")
    if kind:match("^[%w_%-]+$") then
      kinds[kind] = true
    end
  end
  kinds = vim.tbl_keys(kinds)
  table.sort(kinds)
  local list, seen = {}, {}
  for _, parser in ipairs(api.nvim_get_runtime_file("parser/*.so", true)) do
    local lang = vim.fn.fnamemodify(parser, ":t:r")
    if not seen[lang] and lang:match("^[%w_]+$") then
      seen[lang] = true
      local file = assert(vim.uv.fs_realpath(parser))
      assert(file:match("^/nix/store/[%w_./+=%-]+$"), file)
      for _, kind in ipairs(kinds) do
        local paths = vim.treesitter.query.get_files(lang, kind)
        if #paths > 0 then
          local parts = {}
          for i, path in ipairs(paths) do
            parts[i] = table.concat(vim.fn.readfile(path, "b"), "\n")
          end
          local text = table.concat(parts)
          local actual = vim.treesitter.query.get(lang, kind)
          assert(actual == vim.treesitter.query.parse(lang, text), lang .. "/" .. kind .. " mismatch")
          local name = lang .. "." .. kind
          write(root .. "/" .. name, vim.split(text, "\n", { plain = true }))
          table.insert(list, table.concat({ lang, file, name }, " "))
        end
      end
    end
  end
  assert(seen.cpp and seen.typst and #list > 0)
  table.sort(list)
  assert(vim.fn.writefile(list, root .. "/manifest") == 0)
end
local ok, msg = pcall(run)
if not ok then
  print(msg)
  vim.cmd.cquit()
end
