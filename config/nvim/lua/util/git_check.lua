local M = {}

function M.check_items(cwd, output)
  local items, excerpt = {}, false
  for line in output:gmatch("[^\n]+") do
    -- Only whitespace diagnostics print a '+' source line.
    if not (excerpt and line:sub(1, 1) == "+") then
      local file, lnum, message = line:match("^(.+):(%d+): (.+)$")
      if file then
        items[#items + 1] = { filename = vim.fs.joinpath(cwd, file), lnum = tonumber(lnum), text = message }
        excerpt = message ~= "new blank line at EOF." and message ~= "leftover conflict marker"
      else
        excerpt = false
      end
    else
      excerpt = false
    end
  end
  return items
end

function M.check()
  local cwd = vim.fn.getcwd()
  local opts = { cwd = cwd, text = true, env = { LC_ALL = "C" } }
  vim.system(
    { "git", "diff", "--check", "--relative", "--no-color" },
    opts,
    vim.schedule_wrap(function(result)
      -- Git exits with 2 for check findings. A filename can also start with +.
      if result.code ~= 0 and result.code ~= 2 then
        return vim.notify(vim.trim(result.stderr or "Git diff failed"), vim.log.levels.ERROR)
      end
      if result.code == 0 then return vim.notify("No issues in unstaged diff") end
      local items = M.check_items(cwd, result.stdout)
      if #items == 0 then return vim.notify(result.stdout, vim.log.levels.WARN) end
      vim.fn.setqflist({}, " ", { title = "Git diff --check", items = items })
      vim.cmd.copen()
    end)
  )
end

return M
