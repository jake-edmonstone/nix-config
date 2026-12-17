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
    local keys = { ["function.outer"] = "f", ["class.outer"] = "c", ["parameter.inner"] = "a" }
    -- C++ provides all three captures. Compile its expensive query on first motion.
    local captures
    if lang == "cpp" then
      captures = vim.tbl_keys(keys)
    else
      local query = vim.treesitter.query.get(lang, "textobjects")
      captures = query and query.captures or {}
    end
    for _, name in ipairs(captures) do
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
    if #vim.treesitter.query.get_files(lang, "indents") > 0 then
      local b = vim.b[ev.buf]
      b.undo_indent = (b.undo_indent and b.undo_indent .. " | " or "") .. "setlocal indentexpr<"
      vim.bo[ev.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
    end
  end,
})
