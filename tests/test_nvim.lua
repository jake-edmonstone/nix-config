-- Run with nvim and a temporary XDG_STATE_HOME (see tests/README.md).
local api = vim.api
local function check_lsp_pickers()
	local get_clients = vim.lsp.get_clients
	local function client(id)
		return { id = id, supports_method = function(_, method) return method == "textDocument/definition" end }
	end
	local clients = { client(1), client(2) }
	vim.lsp.get_clients = function() return clients end
	local function event(name, id)
		api.nvim_exec_autocmds(name, { group = "LspPickers", data = { client_id = id } })
	end
	event("LspAttach", 1)
	assert(vim.fn.maparg("gd", "n", false, true).buffer == 1)
	assert(vim.fn.maparg("gD", "n") == "" and vim.fn.maparg("grr", "n", false, true).buffer == 0)
	event("LspDetach", 1)
	assert(vim.fn.maparg("gd", "n") ~= "")
	table.remove(clients, 1)
	event("LspDetach", 2)
	vim.lsp.get_clients = get_clients
	assert(vim.fn.maparg("gd", "n") == "")
end

local function check()
	assert(vim.fn.fnamemodify(vim.fn.stdpath("config"), ":t") == "nvim" and not package.loaded.lazy)
	vim.bo.filetype = "xml"
	assert(vim.bo.shiftwidth == 4 and vim.bo.tabstop == 4 and vim.bo.softtabstop == 4)
	vim.bo.filetype = "text"
	assert(vim.wo.spell)
	vim.bo.filetype = "cpp"
	assert(not vim.wo.spell)
	vim.bo.filetype = "text"
	assert(vim.bo.shiftwidth == 2 and vim.bo.tabstop == 2 and vim.bo.softtabstop == 0)
	assert(vim.bo.omnifunc == "")
	vim.bo.filetype = "markdown"
	assert(vim.wo.breakindent and vim.wo.breakindentopt == "list:-1")
	assert(vim.fn.maparg("<Tab>", "i", false, true).buffer == 1)
	vim.bo.filetype = "text"
	assert(vim.bo.indentexpr == "" and vim.fn.maparg("<Tab>", "i", false, true).buffer == 0)
	assert(vim.wo.breakindent and vim.wo.breakindentopt ~= "list:-1")
	assert(vim.wait(1500, function()
		return MiniSurround ~= nil and MiniFiles ~= nil
	end), "deferred mini.surround or mini.files setup timed out")
	assert(vim.fn.maparg("gsn", "n", false, true).callback == MiniSurround.update_n_lines)
	assert(vim.fn.maparg("<C-s>", "i", false, true).desc == "vim.lsp.buf.signature_help()")
	assert(vim.fn.maparg("[t", "n", false, true).desc == ":tprevious")
	assert(vim.fn.maparg("]t", "n", false, true).desc == ":tnext")
	for _, key in ipairs({
		"  ", " sg", " fb", " fr", " fR", " e", " E", " sF", " uh", " uf", " gs", " gd", " ai",
		"grr", "gri", "grt", "gO", "gra", "grn", "[b", "]b", "<C-w>d",
		"U", "Z", "c", "C", "x", "X",
	}) do
		assert(vim.fn.maparg(key, "n") ~= "", "missing mapping: " .. key)
	end
	for _, key in ipairs({
		"==", "H", "L", "<C-h>", "<C-j>", "<C-k>", "<C-s>", "gr", " cd", " cD", " bu", " ci",
		" qq", " qs", " ff", " ,", " /", " o", " O", "[e", "]e", " xt", "gd", "gD",
	}) do
		assert(vim.fn.maparg(key, "n") == "", "unexpected mapping: " .. key)
	end
	check_lsp_pickers()
	local path = vim.fn.tempname() .. "50%.typ"
	assert(not package.loaded["typst-preview.commands"] and not package.loaded["nvim-ts-autotag"])
	vim.cmd.edit(vim.fn.fnameescape(path))
	assert(vim.lsp.config.tinymist.settings.formatterMode == "typstyle" and vim.lsp.config.tinymist.cmd)
	assert(type(vim.lsp.config.tinymist.on_attach) == "function")
	assert(vim.lsp.config.lua_ls.settings.Lua.runtime.version == "LuaJIT" and vim.lsp.config.lua_ls.cmd)
	local context = require("util.prompt.context")
	assert(not vim.tbl_contains(context.names, "@diff"))
	assert(vim.fn.maparg(" ap", "n") == "" and vim.fn.maparg(" ap", "x") == "")
	local resolved = context.inject("@buffer @cursor @unknown", api.nvim_get_current_win())
	local ref = "@" .. vim.fn.fnamemodify(api.nvim_buf_get_name(0), ":.")
	assert(resolved == ref .. " " .. ref .. "#L1 @unknown")
	assert(vim.fn.exists(":TypstPreviewToggle") == 2 and not package.loaded["nvim-ts-autotag"])
	local typst = api.nvim_get_current_buf()
	vim.cmd.Preamble()
	vim.cmd("MyTable 2 3")
	assert(vim.fn.getline(1) == '#import "../course-preamble.typ": *')
	assert(vim.fn.getline(4) == "  ($$, $$, $$),")
	vim.cmd.colorscheme(vim.g.colors_name)
	local tabs = require("config.tabline")
	local function color(group)
		return api.nvim_get_hl(0, { name = group, link = false }).fg
	end
	assert(color("TablineIndicator") == tonumber(vim.g.theme.purple:sub(2), 16))
	for _, group in ipairs({ "MiniTablineModifiedCurrent", "MiniTablineModifiedHidden", "StatuslineModified" }) do
		assert(color(group) == tonumber(vim.g.theme.yellow:sub(2), 16), group)
	end
	assert(tabs.tabline():find("TablineIndicator#▎%%#MiniTablineModifiedCurrent#"))
	local icon, hl = MiniIcons.get("file", path)
	assert(tabs.tabline():find("%#" .. hl .. "#" .. icon .. "%#MiniTablineModifiedCurrent#", 1, true))
	assert(MiniStatusline.active():find("/%#StatuslineModified#%t ●", 1, true))
	vim.cmd.enew()
	assert(tabs.tabline():find("MiniTablineModifiedHidden"))
	assert(tabs.tabline():find("TablineSeparator#▏%%#MiniTablineModifiedHidden#"))
	local ns = api.nvim_create_namespace("nvim-test")
	vim.diagnostic.set(ns, typst, {
		{ lnum = 0, col = 0, message = "error", severity = vim.diagnostic.severity.ERROR },
		{ lnum = 0, col = 0, message = "warning", severity = vim.diagnostic.severity.WARN },
	})
	assert(tabs.tabline():find("50%%.typ ● %#DiagnosticError# 1", 1, true))
	assert(tabs.tabline():find("DiagnosticWarn# 1%#MiniTablineModifiedHidden#", 1, true))
	vim.diagnostic.reset(ns, typst)
	assert(not tabs.tabline():find("Diagnostic"))
	assert(tabs.tabline():find("%#" .. hl .. "#" .. icon .. "%#MiniTablineModifiedHidden#", 1, true))
	assert(vim.fn.exists(":MyTable") == 0)
	vim.cmd.bprevious()
	assert(api.nvim_get_current_buf() == typst)
	api.nvim_feedkeys(" uf", "xt", false)
	assert(vim.g.disable_autoformat)
	vim.cmd.write()
	assert(not tabs.tabline():find("●") and not MiniStatusline.active():find("●"))
	vim.cmd("MyTable 1 1")
	assert(vim.trim(api.nvim_get_current_line()) == "($$,),")
	vim.bo.filetype = "text"
	assert(vim.fn.exists(":MyTable") == 0 and vim.fn.maparg("$", "i") == "")
	-- Different events and patterns should still load the optional plugin only once.
	local packadd, loads = vim.cmd.packadd, 0
	vim.cmd.packadd = function(name)
		if name == "nvim-ts-autotag" then loads = loads + 1 end
		return packadd(name)
	end
	vim.cmd.edit(vim.fn.tempname() .. ".html")
	local vue = vim.fn.tempname() .. ".vue"
	vim.fn.writefile({}, vue)
	vim.cmd.edit(vue)
	vim.cmd.packadd = packadd
	assert(package.loaded["nvim-ts-autotag"] and loads == 1, "expected exactly one autotag load")
	local target = api.nvim_get_current_win()
	MiniFiles.open(vim.uv.cwd())
	local focused = false
	api.nvim_create_autocmd("User", {
		pattern = "MiniPickStart",
		once = true,
		callback = function()
			focused = api.nvim_get_current_win() == MiniPick.get_picker_state().windows.main
			api.nvim_feedkeys(vim.keycode("<CR>"), "nt", false)
		end,
	})
	MiniPick.start({ source = { items = { "tests/README.md" } } })
	assert(focused, "closing MiniFiles stole picker focus")
	assert(api.nvim_get_current_win() == target and vim.fn.expand("%:t") == "README.md")
	print("PASS: nvim mappings, deferred plugins, Typst commands, tabline and statusline")
end

local ok, err = xpcall(check, debug.traceback)
if not ok then
	api.nvim_err_writeln(err)
	vim.cmd.cquit(1)
end
vim.cmd("qa!")
