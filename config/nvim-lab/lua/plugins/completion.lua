-- Native snippets have no pattern triggers. Generate the body for mytable7x3, etc.
local function expand_table(cmp)
  if vim.bo.filetype ~= "typst" then return end
  local col = vim.fn.col(".") - 1
  local before = vim.api.nvim_get_current_line():sub(1, col)
  local start, rows, cols = before:match("%f[%w_]()mytable(%d+)x(%d+)$")
  if not start then return end
  rows, cols = tonumber(rows), tonumber(cols)
  if rows < 1 or cols < 1 or rows * cols > 10000 then
    vim.notify("Expected 1 to 10000 table cells", vim.log.levels.WARN)
    return true
  end

  local line = "  (" .. string.rep([[\$\$]], cols, ", ") .. "),"
  cmp.hide()
  -- Blink uses an expression mapping, so edit only after it returns.
  local body = "#my-table((\n" .. string.rep(line, rows, "\n") .. "\n))$0"
  return string.rep(vim.keycode("<BS>"), col - start + 1)
    .. vim.keycode("<Cmd>") .. "lua vim.snippet.expand(" .. vim.inspect(body) .. ")" .. vim.keycode("<CR>")
end

return {
  {
    "saghen/blink.cmp",
    opts = {
      cmdline = { enabled = false },
      sources = {
        default = {
          "lsp",
          "path",
          "snippets",
          "buffer",
        },
        per_filetype = {
          prompt = { "prompt_ctx" },
        },
        providers = {
          prompt_ctx = {
            module = "util.prompt.blink-source",
            name = "Prompt",
          },
        },
      },
      completion = {
        menu = { border = "none" },
        list = {
          selection = {
            preselect = false,
            auto_insert = false,
          },
        },
        ghost_text = { enabled = false },
      },
      keymap = {
        preset = "enter",
        ["<Tab>"] = {
          expand_table,
          function(cmp)
            return cmp.accept({ index = 1 })
          end,
          "fallback",
        },
        ["<S-Tab>"] = {
          "fallback",
        },
        ["<C-l>"] = { "snippet_forward", "fallback" },
        ["<C-h>"] = { "snippet_backward", "fallback" },
      },
    },
  },
}
