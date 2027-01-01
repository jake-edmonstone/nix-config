local api = vim.api

local function drain()
  local done = false
  vim.schedule(function() done = true end)
  assert(vim.wait(1000, function() return done end))
end

local function spell()
  local original = api.nvim_get_current_win()
  vim.bo.filetype = "text"
  vim.cmd.vsplit()
  drain()
  assert(vim.wo.spell and vim.wo[original].spell, "split before deferred spelling")
  vim.cmd.close()
  vim.cmd.vsplit()
  assert(vim.wo.spell, "split did not inherit spelling")
  vim.wo[0][0].spell = false
  vim.bo.filetype = "markdown"
  drain()
  assert(not vim.wo.spell and vim.wo[original].spell, "manual spell toggle lost")
  vim.cmd.close()
end

local function hidden_spell()
  api.nvim_set_current_buf(api.nvim_create_buf(true, false))
  local buf = api.nvim_get_current_buf()
  api.nvim_buf_set_name(buf, vim.fn.tempname())
  vim.bo.filetype = "text"
  vim.cmd.enew()
  vim.bo.filetype = "conf"
  drain()
  assert(not vim.wo.spell, "spelling leaked into code")
  api.nvim_set_current_buf(buf)
  drain()
  assert(vim.wo.spell, "hidden buffer missed deferred spelling")
  vim.wo[0][0].spell = false
  vim.cmd.enew()
  api.nvim_set_current_buf(buf)
  drain()
  assert(not vim.wo.spell, "returning to the buffer reset manual spelling")
  vim.cmd.enew()
end

local function clients()
  local get_clients = vim.lsp.get_clients
  local function client(id, completion)
    return {
      id = id, name = "server" .. id,
      supports_method = function(_, method)
        return method == "textDocument/definition" or (completion and method == "textDocument/completion")
      end,
    }
  end
  local active = { client(1, true), client(2, true), client(3, false) }
  vim.lsp.get_clients = function() return active end
  local function event(name, id)
    for _, group in ipairs({ "LspCompletion", "LspPickers", "LspStatusline" }) do
      api.nvim_exec_autocmds(name, { group = group, data = { client_id = id } })
    end
  end
  vim.bo.omnifunc = "Previous"
  event("LspAttach", 1)
  event("LspAttach", 2)
  event("LspDetach", 1)
  assert(vim.bo.omnifunc == "v:lua.MiniCompletion.completefunc_lsp")
  assert(vim.b.statusline_servers:find("server2, server3", 1, true))
  table.remove(active, 1)
  event("LspDetach", 2)
  assert(vim.bo.omnifunc == "Previous")
  assert(vim.fn.maparg("gd", "n", false, true).buffer == 1)
  table.remove(active, 1)
  event("LspDetach", 3)
  assert(not vim.b.statusline_servers and vim.fn.maparg("gd", "n") == "")

  active = { client(4, true) }
  event("LspAttach", 4)
  local custom = function() end
  vim.keymap.set("n", "gd", custom, { buffer = true, desc = "LSP definition" })
  vim.bo.omnifunc = "Custom"
  event("LspDetach", 4)
  assert(vim.bo.omnifunc == "Custom" and vim.fn.maparg("gd", "n", false, true).callback == custom)
  vim.lsp.get_clients = get_clients
  vim.bo.omnifunc = ""
  vim.keymap.del("n", "gd", { buffer = true })
end

local function ui()
  vim.bo.filetype = "xml"
  assert(vim.bo.omnifunc == "xmlcomplete#CompleteTags")
  vim.bo.filetype = "typst"
  assert(vim.bo.omnifunc == "")
  vim.cmd("MyTable 1 1")
  assert(vim.fn.getline(2) == "  ($$,),")
  vim.bo.filetype = "text"
  assert(vim.fn.exists(":MyTable") == 0)
  local prompt = require("util.prompt")
  local before = api.nvim_get_hl(0, { name = "PromptFloat", link = false })
  vim.cmd.colorscheme(vim.g.colors_name)
  assert(before.bg and vim.deep_equal(before, api.nvim_get_hl(0, { name = "PromptFloat", link = false })))
  api.nvim_win_set_cursor(0, { 1, 0 })
  prompt.ask()
  assert(api.nvim_win_get_config(0).anchor == "NW")
  vim.cmd.stopinsert()
  api.nvim_buf_set_lines(0, 0, -1, false, { string.rep("word ", vim.o.columns) })
  api.nvim_exec_autocmds("TextChanged", { buffer = 0 })
  assert(api.nvim_win_get_height(0) > 1, "prompt should grow for wrapped text")
  api.nvim_buf_set_lines(0, 0, -1, false, { "short" })
  api.nvim_exec_autocmds("TextChanged", { buffer = 0 })
  assert(api.nvim_win_get_height(0) == 1, "prompt should shrink again")
  api.nvim_win_close(0, true)
  api.nvim_buf_set_name(0, "50%.txt")
  local tabs = require("util.tabline")
  assert(tabs.tabline():find("50%%.txt", 1, true))
  vim.o.columns = 12
  assert(type(tabs.tabline()) == "string")
end

local ok, err = xpcall(function()
  spell()
  hidden_spell()
  clients()
  ui()
  print("PASS: Neovim window, LSP, ftplugin and UI lifecycle")
end, debug.traceback)
if not ok then
  print(err)
  vim.cmd.cquit(1)
end
