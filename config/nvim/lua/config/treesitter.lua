local safely = require("mini.misc").safely
local highlighted = {}

safely("event:BufReadPre,BufNewFile~*.html", function()
  vim.cmd.packadd("nvim-ts-autotag")
  require("nvim-ts-autotag").setup()
end)

vim.api.nvim_create_autocmd("FileType", {
  callback = function(ev)
    if vim.bo[ev.buf].buftype ~= "" then return end
    local lang = vim.treesitter.language.get_lang(ev.match)
    if not lang or not vim.treesitter.language.add(lang) then return end
    vim.treesitter.start(ev.buf, lang)
    highlighted[lang] = true
    if #vim.treesitter.query.get_files(lang, "indents") > 0 then
      local b = vim.b[ev.buf]
      b.undo_indent = (b.undo_indent and b.undo_indent .. " | " or "") .. "setlocal indentexpr<"
      vim.bo[ev.buf].indentexpr = function() return require("nvim-treesitter").indentexpr() end
    end
  end,
})

return {
  is_warm = function(lang) return highlighted[lang] == true end,
  mark_warm = function(lang) highlighted[lang] = true end,
}
