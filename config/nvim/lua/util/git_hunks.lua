local function prepare(item)
  local added, removed, snippet, need_code = false, false, nil, true
  for i = 2, #item.hunk do
    local line = item.hunk[i]
    local sign = line:sub(1, 1)
    if sign == "+" or sign == "-" then
      if not added and not removed then item.lnum = math.max(1, item.lnum + i - 2) end
      added = added or sign == "+"
      removed = removed or sign == "-"
      -- Classify the whole hunk, but show code from the edit Enter jumps to.
      if need_code and (not snippet or sign == "+") then
        local code = line:match("^[+-]%s*(%S.*)")
        if code then
          snippet = code
          if sign == "+" then need_code = false end
        end
      end
    elseif sign == " " and (added or removed) then
      need_code = false
    end
    if not need_code and added and removed then break end
  end
  local sign = added and (removed and "~" or "+") or "-"
  local path = item.path:gsub("%c", " ")
  item.text = ("%s:%d │ %s %s"):format(path, item.lnum, sign, snippet or "[whitespace]")
end

-- Git C-quotes paths with control characters, quotes or backslashes even with quotePath=false.
local escapes = { a = "\a", b = "\b", t = "\t", n = "\n", v = "\v", f = "\f", r = "\r" }
local function patch_path(line)
  local path = line:sub(5):gsub("\t$", "")
  if path:sub(1, 1) == '"' then
    path = path:sub(2, -2):gsub(
      "\\([0-7]?[0-7]?.)",
      function(c) return escapes[c] or (#c == 3 and string.char(tonumber(c, 8))) or c end
    )
  end
  return path:match("^[ab]/(.+)$")
end

-- Build searchable labels from changed code before MiniPick indexes the items.
return function(lines)
  local items, path, item = {}
  for _, line in ipairs(lines) do
    if line:find("^diff %-%-") then
      path, item = nil, nil
    elseif line:find("^@@ ") then
      local start = line:match("^@@ %-%d+,?%d* %+(%d+),?%d* @@")
      if path and start then
        item = { path = path, lnum = tonumber(start), hunk = { line } }
        items[#items + 1] = item
      end
    elseif item then
      item.hunk[#item.hunk + 1] = line
    elseif line:find("^%-%-%- ") or line:find("^%+%+%+ ") then
      path = patch_path(line) or path -- Deletions have +++ /dev/null.
    end
  end
  for _, hunk in ipairs(items) do
    prepare(hunk)
  end
  return items
end
