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

local function check_picker_colors()
	for suffix, key in pairs({ Normal = "foreground", Staged = "green", Unstaged = "red", Mixed = "yellow", Ignored = "comment" }) do
		local hl = api.nvim_get_hl(0, { name = "GitStatus" .. suffix })
		assert(hl.fg == tonumber(vim.g.theme[key]:sub(2), 16))
	end
	local render = require("util.pick")
	local buf = api.nvim_create_buf(false, true)
	local ns = api.nvim_create_namespace("picker_syntax")
	local function has(row, group, expected)
		for _, mark in ipairs(api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })) do
			if mark[2] == row and mark[4].hl_group == group then
				if not expected then return true end
				local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
				return line:sub(mark[3] + 1, mark[4].end_col) == expected
			end
		end
		return false
	end

	vim.bo.filetype = "lua"
	local function entry(path, text)
		return table.concat({ path, "1", "1", text }, "\0")
	end
	local grep = render.locations()
	grep(buf, {
		entry("a│1│2│file.lua", "local x = 2"),
		entry("b.cpp", "int x = 2;"),
		entry("c.unknown", "plain text"),
		entry("d.typ", "#let x = 123"),
	}, {})
	assert(has(0, "@keyword.lua") and has(1, "@type.builtin.cpp", "int"))
	assert(has(2, "Number") and has(3, "@number.typst", "123"))
	grep(buf, {}, {})
	assert(#api.nvim_buf_get_extmarks(buf, ns, 0, -1, {}) == 0)
	local source = api.nvim_get_current_buf()
	local lines = render.locations(source)
	lines(buf, { { bufnr = source, lnum = 3, text = "  3\0\tlocal π = 2" } }, { "π" })
	assert(has(0, "Number", "3") and has(0, "@keyword.lua", "local") and has(0, "MiniPickMatchRanges", "π"))
	local path = "a│1│2│ missing.lua"
	local prefix = path .. "│12│4│ "
	grep(buf, { {
		path = path, lnum = 12, col = 4, text_start_col = #prefix, text = prefix .. "\tlocal π = 2",
	} }, { "π" })
	assert(has(0, "Number", "12") and has(0, "@keyword.lua", "local") and has(0, "MiniPickMatchRanges", "π"))
	assert(vim.fn.bufnr(path) == -1)

	local win = api.nvim_open_win(buf, false, {
		relative = "editor", row = 0, col = 0, width = 40, height = 2, style = "minimal",
	})
	local function displayed()
		local line = api.nvim_buf_get_lines(buf, 0, 1, false)[1]
		for _, m in ipairs(api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })) do
			if m[4].conceal then return line:sub(1, m[3]) .. m[4].conceal .. line:sub(m[4].end_col + 1) end
		end
		return line
	end
	local long = ("界"):rep(50) .. "target"
	local items = { { bufnr = source, lnum = 3, text = "3\0" .. long } }
	lines(buf, items, { "t", "g", "t" })
	assert(api.nvim_get_namespaces().MiniPickRanges, "MiniPick match namespace changed")
	assert(displayed() == "3│…" .. ("界"):rep(12) .. "target")
	assert(vim.wo[win].conceallevel == 2 and vim.wo[win].concealcursor == "nvic")
	assert(api.nvim_buf_get_lines(buf, 0, 1, false)[1] == "3│" .. long)
	lines(buf, items, { "界" })
	assert(displayed() == "3│" .. long)
	grep(buf, { entry("a.lua", long) }, { "t", "g", "t" })
	assert(displayed():find("a.lua│1│1│…", 1, true) and vim.fn.strdisplaywidth(displayed()) < 40)
	api.nvim_win_close(win, true)

	local parse = vim.treesitter.get_string_parser
	local calls = 0
	vim.treesitter.get_string_parser = function(...)
		calls = calls + 1
		return parse(...)
	end
	local first = entry("a.lua", "local x = 1")
	local moved = entry("longer-name.lua", "local x = 1")
	grep(buf, { first }, {})
	grep(buf, { entry("a.lua", "local x = 2"), moved }, { "x" })
	vim.treesitter.get_string_parser = parse
	assert(calls == 2 and has(1, "@keyword.lua", "local"), "reuse captures at the new offset")
	grep(buf, {}, {})
	vim.treesitter.get_string_parser = function() error("cache should be empty") end
	grep(buf, { first }, {})
	vim.treesitter.get_string_parser = parse
	assert(not has(0, "@keyword.lua"), "captures survived an empty screen")

	local dense = {}
	for i = 1, 40 do dense[i] = entry("a.lua", ("x=1;"):rep(20)) end
	grep(buf, dense, {})
	local marks = api.nvim_buf_get_extmarks(buf, ns, 0, -1, {})
	assert(#marks > 0 and #marks <= 2048 and marks[#marks][2] < 39)
	local per_row = #api.nvim_buf_get_extmarks(buf, ns, { 0, 0 }, { 0, -1 }, {})
	assert(#marks == (marks[#marks][2] + 1) * per_row, "budget left a partially highlighted row")
	assert(has(39, "Number", "1"))

	local hunks = require("util.pick.hunks")
	hunks.show(buf, {}, {})
	hunks.show(buf, {}, { "x" })
	assert(vim.deep_equal(api.nvim_buf_get_lines(buf, 0, -1, false), { "" }))
	local items = require("util.git_hunks")({
		"diff --git a/a.lua b/a.lua", "--- a/a.lua", "+++ b/a.lua",
		"@@ -1 +1 @@ function example()", "-local x = 1", "+local x = 2",
		"@@ -19,2 +23,1 @@", " context", "-  return x",
		"@@ -30,1 +33,3 @@", " context", "+", "+return x",
		"diff --git a/odd:12 │ + old.lua b/odd:12 │ + old.lua",
		"--- a/odd:12 │ + old.lua\t", "+++ b/odd:12 │ + old.lua\t",
		"@@ -5,2 +5,2 @@", "-first", " context", "+later",
		"@@ -7,0 +8 @@", "+  ",
		"diff --git a/deleted.lua b/deleted.lua", "--- a/deleted.lua", "+++ /dev/null",
		"@@ -1 +0,0 @@", "-gone",
		"diff --git a/binary b/binary", "Binary files a/binary and b/binary differ",
		"diff --git a/new b/new", "--- /dev/null", [=[+++ "b/é\t\"new.lua"]=],
		"@@ -0,0 +1 @@", "+++ b/not-a-header",
	})
	assert(#items == 7)
	local item = items[1]
	assert(item.text == "a.lua:1 │ ~ local x = 2")
	assert(items[2].text == "a.lua:24 │ - return x")
	assert(items[3].text == "a.lua:34 │ + return x")
	assert(items[4].text == "odd:12 │ + old.lua:5 │ ~ first")
	assert(items[5].text:find("+ [whitespace]", 1, true))
	assert(items[6].path == "deleted.lua" and items[6].lnum == 1)
	assert(items[7].path == "é\t\"new.lua" and items[7].hunk[2] == "+++ b/not-a-header")
	hunks.show(buf, items, {})
	assert(has(0, "MiniDiffSignChange", "~") and has(0, "@keyword.lua") and not has(0, "PickerDiffAdd"))
	assert(not has(0, "PickerDiffDelete"))
	assert(has(1, "MiniDiffSignDelete", "-") and has(1, "@keyword.return.lua") and not has(1, "PickerDiffDelete"))
	assert(has(2, "MiniDiffSignAdd", "+") and not has(2, "PickerDiffAdd"))
	assert(has(3, "MiniDiffSignChange", "~"))
	hunks.preview(buf, item)
	assert(vim.deep_equal(api.nvim_buf_get_lines(buf, 0, -1, false), { "-local x = 1", "+local x = 2" }))
	assert(has(0, "@keyword.lua") and has(1, "@keyword.lua"))
	assert(has(0, "PickerDiffDelete") and has(1, "PickerDiffAdd"))
	assert(has(0, "MiniDiffSignDelete", "-") and has(1, "MiniDiffSignAdd", "+"))
	assert(not vim.treesitter.highlighter.active[buf], "preview should only parse source snippets")
	for _, mark in ipairs(api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })) do
		local d = mark[4]
		if d.hl_group == "PickerDiffAdd" or d.hl_group == "PickerDiffDelete" then
			assert(d.hl_eol and d.end_row == mark[2] + 1 and d.end_col == 0)
			local color = api.nvim_get_hl(0, { name = d.hl_group, link = false })
			assert(color.bg and not color.fg)
		end
	end
	item.hunk = { "@@ -1,2 +1,2 @@", " local x = 1", "-return x", "+return x + 1" }
	hunks.preview(buf, item)
	local keywords = 0
	for _, mark in ipairs(api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })) do
		if mark[2] == 0 and mark[4].hl_group == "@keyword.lua" then keywords = keywords + 1 end
	end
	assert(keywords == 1, "context should be highlighted once")

	item.path, item.hunk = "b.cpp", { "@@ -0,0 +1 @@", "+int x = 2;" }
	hunks.preview(buf, item)
	assert(has(0, "@type.builtin.cpp", "int"))
	local called = false
	vim.treesitter.get_string_parser = function() called = true end
	grep(buf, { entry("a.lua", ""), entry("a.lua", " \t ") }, {})
	vim.treesitter.get_string_parser = parse
	assert(not called, "blank lines should not be parsed")
	local failures = 0
	vim.treesitter.get_string_parser = function(text, lang, ...)
		if lang ~= "cpp" then return parse(text, lang, ...) end
		failures = failures + 1
		error("parser unavailable")
	end
	grep(buf, { entry("b.cpp", "int x;"), entry("c.cpp", "int y;"), entry("ok.typ", "#let y = 3") }, {})
	assert(has(0, "Number") and not has(0, "@type.builtin.cpp"))
	assert(failures == 1 and has(2, "@number.typst", "3"))
	hunks.preview(buf, item)
	vim.treesitter.get_string_parser = parse
	assert(api.nvim_buf_get_lines(buf, 0, 1, false)[1] == "+int x = 2;")
	for i = 2, 81 do item.hunk[i] = "+" .. ("x+1;"):rep(30) end
	hunks.preview(buf, item)
	assert(#api.nvim_buf_get_extmarks(buf, ns, 0, -1, {}) == 0, "dense hunk retained partial syntax")
	for i = 2, 501 do item.hunk[i] = "+int x;" end
	hunks.preview(buf, item)
	assert(api.nvim_buf_line_count(buf) == 500 and not has(0, "PickerDiffAdd"))
	assert(not vim.treesitter.highlighter.active[buf], "oversized preview retained diff highlighter")
	api.nvim_buf_delete(buf, { force = true })
	vim.bo.filetype = ""
end

local function check()
	check_picker_colors()
	assert(vim.fn.fnamemodify(vim.fn.stdpath("config"), ":t") == "nvim" and not package.loaded.lazy)
	vim.bo.filetype = "xml"
	assert(vim.bo.shiftwidth == 4 and vim.bo.tabstop == 4 and vim.bo.softtabstop == 4)
	vim.bo.filetype = "text"
	assert(not vim.wo.spell, "spell loading should be deferred")
	assert(vim.wait(1000, function() return vim.wo.spell end))
	vim.api.nvim_set_current_buf(vim.api.nvim_create_buf(true, false))
	vim.bo.filetype = "cpp"
	assert(not vim.wo.spell)
	vim.bo.filetype = "text"
	vim.bo.filetype = "cpp"
	local flushed = false
	vim.schedule(function() flushed = true end)
	assert(vim.wait(1000, function() return flushed end))
	assert(not vim.wo.spell, "stale spell callback enabled spelling for C++")
	vim.bo.filetype = "text"
	assert(vim.bo.shiftwidth == 2 and vim.bo.tabstop == 2 and vim.bo.softtabstop == 0)
	assert(vim.bo.omnifunc == "")
	vim.bo.filetype = "markdown"
	assert(vim.wo.breakindent and vim.wo.breakindentopt == "list:-1")
	assert(vim.fn.maparg("<Tab>", "i", false, true).buffer == 1)
	assert(vim.fn.maparg("<Tab>", "i", false, true).callback() == "<cmd>AutolistTab<cr>")
	vim.bo.filetype = "text"
	assert(vim.bo.indentexpr == "" and vim.fn.maparg("<Tab>", "i", false, true).buffer == 0)
	assert(vim.fn.maparg("<Tab>", "i", false, true).callback() == "<Tab>")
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
	local ref = vim.fn.fnamemodify(api.nvim_buf_get_name(0), ":.")
	assert(resolved == ref .. " " .. ref .. ":1 @unknown")
	assert(context.prefix("(@cur") == "@cur" and not context.prefix("git@buf"))
	assert(context.inject("git@buffer.example (@buffer)", api.nvim_get_current_win()) == "git@buffer.example (" .. ref .. ")")
	local notify = vim.notify
	vim.notify = function() end
	assert(not context.inject("@buffer", api.nvim_get_current_win(), api.nvim_get_current_buf() + 1))
	vim.notify = notify
	assert(vim.fn.exists(":TypstPreviewToggle") == 2 and not package.loaded["nvim-ts-autotag"])
	local typst = api.nvim_get_current_buf()
	vim.cmd.Preamble()
	vim.cmd("MyTable 2 3")
	api.nvim_buf_set_mark(0, "<", 1, 0, {})
	api.nvim_buf_set_mark(0, ">", 4, 0, {})
	assert(context.inject("@selection", api.nvim_get_current_win()) == ref .. ":1-4")
	local ns = api.nvim_create_namespace("prompt-test")
	vim.diagnostic.set(ns, 0, { { lnum = 0, col = 0, message = "test\nerror" } })
	assert(context.inject("@diagnostics", api.nvim_get_current_win()) == ref .. ":1: test error")
	vim.diagnostic.reset(ns, 0)
	api.nvim_buf_set_name(0, path .. " draft.typ")
	assert(context.inject("@buffer", api.nvim_get_current_win()) == '"' .. ref .. ' draft.typ"')
	api.nvim_buf_set_name(0, path)
	assert(vim.fn.getline(1) == '#import "../course-preamble.typ": *')
	assert(vim.fn.getline(4) == "  ($$, $$, $$),")
	vim.cmd.colorscheme(vim.g.colors_name)
	local tabs = require("util.tabline")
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
	-- Only HTML triggers autotag, once across both new and existing files.
	local packadd, loads = vim.cmd.packadd, 0
	vim.cmd.packadd = function(name)
		if name == "nvim-ts-autotag" then loads = loads + 1 end
		return packadd(name)
	end
	for _, ext in ipairs({ ".jsx", ".tsx", ".vue", ".svelte" }) do
		vim.cmd.edit(vim.fn.tempname() .. ext)
		assert(loads == 0, "unexpected autotag load for " .. ext)
	end
	vim.cmd.edit(vim.fn.tempname() .. ".html")
	local html = vim.fn.tempname() .. ".html"
	vim.fn.writefile({}, html)
	vim.cmd.edit(html)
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
	MiniPick.start({ source = { items = { "tests/test_nvim.lua" } } })
	assert(focused, "closing MiniFiles stole picker focus")
	assert(api.nvim_get_current_win() == target and vim.fn.expand("%:t") == "test_nvim.lua")
	print("PASS: nvim mappings, deferred plugins, Typst commands, tabline and statusline")
end

local ok, err = xpcall(check, debug.traceback)
if not ok then
	api.nvim_err_writeln(err)
	vim.cmd.cquit(1)
end
vim.cmd("qa!")
