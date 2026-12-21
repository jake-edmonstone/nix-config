local M = {}

function M.check()
  local cwd = vim.fn.getcwd()
  vim.system({ "git", "diff", "--check", "--relative" }, { cwd = cwd, text = true }, vim.schedule_wrap(function(result)
    -- Git exits with 2 for check findings. A filename can also start with +.
    if result.code ~= 0 and result.code ~= 2 then
      return vim.notify(vim.trim(result.stderr or "Git diff failed"), vim.log.levels.ERROR)
    end
    if result.code == 0 then return vim.notify("No issues in unstaged diff") end
    local items, excerpt = {}, false
    for line in result.stdout:gmatch("[^\n]+") do
      local file, lnum, message = line:match("^(.-):(%d+): (.+)$")
      if excerpt and vim.startswith(line, "+") then
        excerpt = false
      elseif file then
        excerpt = true
        items[#items + 1] = { filename = vim.fs.joinpath(cwd, file), lnum = tonumber(lnum), text = message }
      end
    end
    if #items == 0 then return vim.notify(result.stdout, vim.log.levels.WARN) end
    vim.fn.setqflist({}, " ", { title = "Git diff --check", items = items })
    vim.cmd.copen()
  end))
end

function M.entries(output)
  local fields = output:gmatch("([^%z]+)%z")
  return function()
    local record = fields()
    if not record then return end
    local status = record:sub(1, 2)
    -- Porcelain -z puts the destination first, then the old path.
    if status:find("[RC]") then fields() end
    return status, record:sub(4)
  end
end

function M.pick()
  local root = vim.fs.root(vim.fn.getcwd(), ".git")
  if not root then return vim.notify("Not in a Git repository", vim.log.levels.WARN) end
  local ns = vim.api.nvim_create_namespace("git_status_picker")
  MiniPick.builtin.cli({
    command = { "git", "--no-optional-locks", "status", "--porcelain=v1", "-z", "-uall" },
    postprocess = function(lines)
      local items = {}
      for status, path in M.entries(table.concat(lines, "\n")) do
        items[#items + 1] = { text = status .. " " .. vim.fn.strtrans(path), path = path }
      end
      return items
    end,
  }, {
    source = {
      name = "Git status",
      cwd = root,
      show = function(buf, items, query)
        MiniPick.default_show(buf, items, query)
        vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
        for i, item in ipairs(items) do
          local staged = item.text:sub(1, 2):match("^[^ ?U]") ~= nil
          vim.api.nvim_buf_set_extmark(buf, ns, i - 1, 0, {
            end_col = 1, hl_group = staged and "MiniFilesGitStaged" or "MiniFilesGitUnstaged",
          })
          vim.api.nvim_buf_set_extmark(buf, ns, i - 1, 1, { end_col = 2, hl_group = "MiniFilesGitUnstaged" })
        end
      end,
    },
  })
end

return M
