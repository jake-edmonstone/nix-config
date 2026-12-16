vim.api.nvim_create_autocmd({ "BufReadPre", "BufNewFile", "StdinReadPre" }, {
  once = true,
  callback = function()
    local lsp = vim.lsp
    lsp.config("tinymist", { settings = { formatterMode = "typstyle" } })
    lsp.config(
      "lua_ls",
      {
        settings = {
          Lua = {
            runtime = { version = "LuaJIT" },
            diagnostics = { globals = { "vim", "Snacks" } },
            workspace = { checkThirdParty = false, library = { vim.env.VIMRUNTIME } },
          },
        },
      }
    )
    lsp.enable({
      "tinymist",
      "lua_ls",
      "nil_ls",
      "pyright",
      "ruff",
      "bashls",
      "clangd",
      "jsonls",
      "html",
      "cssls",
      "ts_ls",
    })
  end,
})
vim.filetype.add({ extension = { lean = "lean" } })
vim.api.nvim_create_autocmd({ "BufReadPre", "BufNewFile" }, {
  pattern = "*.lean",
  once = true,
  callback = function()
    vim.cmd.packadd("lean.nvim")
    require("lean").setup({ mappings = true })
  end,
})
require("treesitter-context").setup({ max_lines = 0 })
require("nvim-treesitter-textobjects").setup({})
vim.api.nvim_create_autocmd({ "BufReadPre", "BufNewFile" }, {
  pattern = { "*.html", "*.tsx", "*.jsx", "*.vue", "*.svelte" },
  once = true,
  callback = function()
    vim.cmd.packadd("nvim-ts-autotag")
    require("nvim-ts-autotag").setup()
  end,
})
local function undo_map(buf, mode, lhs)
  local b = vim.b[buf]
  local cmd = ("execute '%sunmap <buffer> %s'"):format(mode, lhs)
  b.undo_ftplugin = b.undo_ftplugin and b.undo_ftplugin .. " | " .. cmd or cmd
end

vim.api.nvim_create_autocmd("FileType", {
  callback = function(ev)
    if vim.bo[ev.buf].buftype ~= "" then
      return
    end
    local lang = vim.treesitter.language.get_lang(ev.match)
    if not lang or not vim.treesitter.language.add(lang) then
      return
    end
    vim.treesitter.start(ev.buf, lang)
    local query = vim.treesitter.query.get(lang, "textobjects")
    local keys = { ["function.outer"] = "f", ["class.outer"] = "c", ["parameter.inner"] = "a" }
    for _, name in ipairs(query and query.captures or {}) do
      local key = keys[name]
      if key then
        local capture = "@" .. name
        for prefix, direction in pairs({ ["]"] = "next", ["["] = "previous" }) do
          for suffix, position in pairs({ [key] = "start", [key:upper()] = "end" }) do
            local method = "goto_" .. direction .. "_" .. position
            vim.keymap.set({ "n", "x", "o" }, prefix .. suffix, function()
              if key == "c" and vim.wo.diff then
                return vim.cmd.normal({ prefix .. suffix, bang = true })
              end
              require("nvim-treesitter-textobjects.move")[method](capture, "textobjects")
            end, { buffer = ev.buf, desc = direction .. " " .. capture .. " " .. position })
            for _, mode in ipairs({ "n", "x", "o" }) do
              undo_map(ev.buf, mode, prefix .. suffix)
            end
          end
        end
      end
    end
    if vim.treesitter.query.get(lang, "indents") then
      vim.bo[ev.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
    end
  end,
})
vim.api.nvim_create_autocmd("FileType", {
  pattern = "typst",
  once = true,
  callback = function()
    vim.cmd.packadd("typst-preview.nvim")
    require("typst-preview").setup({
      open_cmd = "open -b net.imput.helium %s",
      dependencies_bin = { tinymist = "tinymist", websocat = "websocat" },
    })
  end,
})
vim.api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  once = true,
  callback = function()
    vim.cmd.packadd("render-markdown.nvim")
    require("render-markdown").setup({
      code = { sign = false, width = "block", right_pad = 1 },
      heading = { sign = false, icons = {} },
      checkbox = { enabled = false },
    })
    require("autolist").setup()
  end,
})
vim.api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  callback = function(ev)
    vim.keymap.set("n", "o", "o<cmd>AutolistNewBullet<cr>", { buffer = ev.buf, desc = "Continue list below" })
    vim.keymap.set("n", "O", "O<cmd>AutolistNewBulletBefore<cr>", { buffer = ev.buf, desc = "Continue list above" })
    vim.keymap.set("n", "<CR>", "<cmd>AutolistToggleCheckbox<cr><CR>", { buffer = ev.buf, desc = "Toggle checkbox" })
    vim.keymap.set("i", "<Tab>", "<cmd>AutolistTab<cr>", { buffer = ev.buf, desc = "Indent list item" })
    vim.keymap.set("i", "<S-Tab>", "<cmd>AutolistShiftTab<cr>", { buffer = ev.buf, desc = "Dedent list item" })
    vim.keymap.set("i", "<CR>", "<CR><cmd>AutolistNewBullet<cr>", { buffer = ev.buf, desc = "Continue list" })
    for _, lhs in ipairs({ "o", "O", "<CR>" }) do
      undo_map(ev.buf, "n", lhs)
    end
    for _, lhs in ipairs({ "<Tab>", "<S-Tab>", "<CR>" }) do
      undo_map(ev.buf, "i", lhs)
    end
  end,
})
