local api, ts = vim.api, vim.treesitter
local ns = api.nvim_create_namespace("picker_syntax")
local labels = api.nvim_create_namespace("picker_labels")
local languages = require("config.treesitter")
-- Parsing and placing extmarks block picker input. Bound both the amount of
-- source text and the number of captures, since even short diffs can be dense.
local max_bytes, max_marks = 16384, 2048

local function language(path)
  local ok, ft = pcall(vim.filetype.match, { filename = path })
  return ok and ft and ts.language.get_lang(ft)
end

local function mark(buf, row, from, to, group)
  if to <= from then return end
  api.nvim_buf_set_extmark(buf, labels, row, from, { end_col = to, hl_group = group, priority = 120 })
end

local function syntax(buf, lang, lines, rows, offset, remaining, spans)
  if #lines == 0 then return remaining end
  local query = ts.query.get(lang, "highlights")
  if not query then return remaining end
  local text = table.concat(lines, "\n")
  local parser = ts.get_string_parser(text, lang)
  local root = parser:parse()[1]:root()
  languages.mark_warm(lang)
  for id, node, meta in query:iter_captures(root, text) do
    local capture = query.captures[id]
    if capture:sub(1, 1) ~= "_" and capture ~= "spell" and capture ~= "nospell" then
      local first, start, last, stop = node:range()
      local data = meta[id]
      if data then
        local range = ts.get_range(node, text, data)
        first, start, last, stop = range[1], range[2], range[4], range[5]
      end
      -- Keep relative capture priorities between diff and MiniPick matches.
      local priority = tonumber((data and data.priority) or meta.priority) or vim.hl.priorities.treesitter
      for i = first, math.min(last, #lines - 1) do
        local left = i == first and start or 0
        local right = i == last and stop or #lines[i + 1]
        if rows[i + 1] and right > left then
          if remaining == 0 then return nil end
          remaining = remaining - 1
          local opts = {
            end_col = offset + right,
            hl_group = "@" .. capture .. "." .. lang,
            priority = math.max(101, math.min(199, priority + 20)),
          }
          api.nvim_buf_set_extmark(buf, ns, rows[i + 1], offset + left, opts)
          if spans then spans[#spans + 1] = { left, right, opts } end
        end
      end
    end
  end
  return remaining
end

local function show(buf, items, query, icons)
  MiniPick.default_show(buf, items, query, { show_icons = icons })
  api.nvim_buf_clear_namespace(buf, labels, 0, -1)
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  return api.nvim_buf_get_lines(buf, 0, -1, false)
end

local function snippets(buf, langs, previous, visible)
  local remaining, bytes = max_marks, 0
  return function(key, line, row, code)
    if remaining == 0 or #line - code >= 300 then return end
    if not line:find("%S", code) then return end
    if langs[key] == nil then langs[key] = language(key) or false end
    local lang = langs[key]
    -- Don't load new grammars while filtering. Uncached queries can still
    -- trigger synchronous pattern analysis even with the Nix cache.
    if not languages.is_warm(lang) then return end
    bytes = bytes + #line - code + 1
    if bytes > max_bytes then return end
    local text, offset = line:sub(code), code - 1
    local id = visible and (lang .. "\0" .. text)
    local spans = id and (visible[id] or previous[id])
    if spans then
      if #spans > remaining then
        remaining = 0
        return
      end
      -- The same snippet can move to another row or follow a different prefix.
      for _, span in ipairs(spans) do
        local left, right, opts = unpack(span)
        opts.end_col = offset + right
        api.nvim_buf_set_extmark(buf, ns, row, offset + left, opts)
      end
      remaining = remaining - #spans
      visible[id] = spans
      return
    end
    spans = id and {}
    local ok, left = pcall(syntax, buf, lang, { text }, { row }, offset, remaining, spans)
    if ok and left and spans then visible[id] = spans end
    -- Drop only the incomplete row, not the completed rows above it.
    if not ok or not left then api.nvim_buf_clear_namespace(buf, ns, row, row + 1) end
    remaining = ok and left or 0
  end
end

return {
  labels = labels,
  ns = ns,
  mark = mark,
  show = show,
  snippets = snippets,
  syntax = syntax,
  language = language,
  max_marks = max_marks,
  max_bytes = max_bytes,
}
