local src = [[#import "foo": (
  bar,
  baz,
)
= Introduction <intro>
- A list item with $ f(x) = x^2 $
  continuation
#let demo(x) = {
  if x > 1 {
    (x, 1)
  } else {
    (0, 1)
  }
}
#emph[Proof.] We use @intro.
$ sum_(k=1)^n k = (n (n+1))/2 $
]] .. ("== Next\nMore text $ a + b $.\n"):rep(100)
local function run()
  local out = {}
  for _, lang in ipairs({ "typst", "cpp" }) do
    local lines = vim.split(lang == "typst" and src or [[#include <vector>
template<class T> struct Foo { T a; T fn() const {return a;} };
int main() { Foo<int> foo{1};return foo.fn(); }
]], "\n")
    vim.cmd.enew({ bang = true })
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
    vim.bo.filetype = lang
    local parser = vim.treesitter.get_parser()
    local node = parser:parse()[1]:root()
    for _, kind in ipairs({ "highlights", "indents", "injections", "folds", "context", "textobjects" }) do
      local q = vim.treesitter.query.get(lang, kind)
      if q then
        local function digest(query)
          local v = {}
          for id, n in query:iter_captures(node, 0, 0, -1) do
            v[#v + 1] = query.captures[id] .. table.concat({ n:range() }, ":")
          end
          return #v .. " " .. vim.fn.sha256(table.concat(v, ";"))
        end
        local parts = {}
        for i, p in ipairs(vim.treesitter.query.get_files(lang, kind)) do
          parts[i] = table.concat(vim.fn.readfile(p, "b"), "\n")
        end
        local expected = digest(vim.treesitter.query.parse(lang, table.concat(parts) .. "\n; deliberately not cached"))
        assert(expected == digest(q), kind)
        table.insert(out, lang .. " " .. kind .. " " .. expected)
      end
    end
    vim.cmd("silent normal! gg=G")
    table.insert(
      out,
      lang .. " indent " .. vim.fn.sha256(table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n"))
    )
  end
  assert(#out > 2 and vim.fn.writefile(out, vim.env.OUTPUT) == 0)
end
local ok, msg = pcall(run)
if not ok then
  print(msg)
  vim.cmd.cquit()
end
