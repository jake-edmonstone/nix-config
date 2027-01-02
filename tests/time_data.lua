-- Run with TZ=America/Toronto. No real Rex server or Timewarrior database.
local timestamps = {
	["2026-12-21T04:30:00Z"] = 1797827400,
	["2026-12-21T06:00:00Z"] = 1797832800,
	["2026-12-21T07:00:00Z"] = 1797836400,
	["2026-03-08T06:30:00Z"] = 1772951400,
	["2026-03-08T07:30:00Z"] = 1772955000,
	["2027-01-01T04:30:00Z"] = 1798777800,
	["2027-01-01T05:30:00Z"] = 1798781400,
}
rex = { time = { parse = function(iso) return assert(timestamps[iso], iso) end } }
local model = dofile("config/rex/time_data.lua")
local data = model.read({
	{ id = 4, start = "20260308T063000Z", ["end"] = "20260308T073000Z", tags = { "task:DST" } },
	{ id = 3, start = "20261221T043000Z", ["end"] = "20261221T060000Z", tags = { "task:Study" } },
	{ id = 2, start = "20261221T060000Z", ["end"] = "20261221T070000Z", tags = { "task:Study" } },
	{ id = 1, start = "20270101T043000Z", tags = { "task:today" } },
})
local monday = timestamps["2026-12-21T07:00:00Z"]
local report = model.summary(data, monday, "week", 0)
assert(report.day == 3600 and report.week == 3600 and report.month == 9000)
assert(report.bars[1].seconds == 3600 and model.summary(data, monday, "week", -1).bars[7].seconds == 5400)
assert(#data.tasks == 3 and data.tasks[2].name == "Study")
assert(data.byKey["task:Study"] == data.tasks[2] and report.totals["task:Study"] == 3600)
assert(model.summary(data, timestamps["2026-03-08T07:30:00Z"], "day", 0).sum == 3600)
local january = timestamps["2027-01-01T05:30:00Z"]
assert(model.summary(data, january, "month", 0).sum == 0)
assert(model.summary(data, january, "month", -1).sum == 12600)
assert(model.summary(data, january, "day", -1).totals["task:today"] == 3600)
assert(model.summary(model.read({}), january, "week", 0).sum == 0)

-- Exercise the block callbacks using a changing export and a fake clock.
local block, rows, midnight, stopped
local function interval(id, name)
	return { id = id, start = "20261221T043000Z", ["end"] = "20261221T060000Z", tags = { name } }
end
rows = { interval(2, "task:Study notes"), interval(1, "task:Study") }
assert(not pcall(model.read, { interval(1, "Study") }))
assert(model.read({ interval(1, "task:a, b") }).tasks[1].name == "a, b")
package.loaded.time_data = model
package.loaded.time_config = { timew = "timew" }
rex.block_type = function(spec) block = spec end
rex.exec = function(argv)
	assert(argv[2] == "export")
	return { ok = true, stdout = "fixture" }
end
rex.json = { decode = function() return rows end }
rex.text = { width = string.len } -- ASCII task names in these fixtures
rex.tui = {
	style = function() return function(text) return text end end,
}
dofile("config/rex/tracker.lua")
local realTime = os.time
os.time = function(t) return t and realTime(t) or january end
local b = {
	state = {}, cache = {}, options = {},
	redraw = function() end,
	after = function(_, delay, fn)
		assert(delay == 23.5 * 3600)
		midnight = fn
	end,
	every = function(_, delay)
		assert(delay == 1)
		return { stop = function() stopped = true end }
	end,
}
block.create(b)
local bindings = {}
for _, method in pairs(block.methods) do
	for _, key in ipairs(method.keys) do
		assert(method.title and not bindings[key])
		bindings[key] = method.run
	end
end
local function press(key)
	bindings[key](b)
end
assert(not block.key and not bindings["?"])
-- The two equal intervals are in December, not the current January.
local frame = { height = 24, width = 56 }
function frame:cut_left() return self end
function frame:cut_top() return self, self end
function frame:hints() return {} end
local percentages, barX = {}, nil
function frame:print(x, _, text)
	if x ~= 9 and text:find("█") then barX = x end
	if text:match("%%$") then table.insert(percentages, text) end
end
block.methods.month.run(b)
block.draw(b, frame)
assert(#percentages == 0)
press("h")
frame.width = 55
block.draw(b, frame)
assert(#percentages == 0)
frame.width = 56
block.draw(b, frame)
assert(percentages[1] == " 50%" and percentages[2] == " 50%")
press("l")
assert(b.state.offset == 0)
function b.cache.periods:at() return "3" end
b.state.offset = -1
block.on.mouse(b, { kind = "press", button = "left" })
assert(b.state.offset == 0 and b.state.view == "month")
press("h")
assert(barX == 16) -- capped at 30% of 56
frame.width = 80
block.draw(b, frame)
assert(barX == 4 + #"Study notes" + 2)
block.methods.week.run(b)
b.cache.summary = {}
midnight(b)
assert(not b.cache.summary)
press("j")
assert(b.state.taskKey == "task:Study notes")
b.cache = {}
block.create(b)
assert(b.cache.selected == 2)
for _, view in ipairs({ "month", "week", "day" }) do
	b.state.offset = -1
	block.methods[view].run(b)
	assert(b.state.view == view and b.state.offset == 0 and not b.cache.summary)
end
local toggles = 0
package.loaded.quick_terminal = function()
	toggles = toggles + 1
	return true
end
b.options.quick = true
press("q")
press("esc")
assert(toggles == 2)
package.loaded.quick_terminal = function() return nil, "offline" end
press("q")
assert(b.cache.error == "offline")
rows = { interval(3, "task:Study notes"), interval(2, "task:Study"), { id = 1, start = "20270101T043000Z", tags = { "task:Other" } } }
block.on.focus(b, { focused = true })
assert(b.cache.selected == 3 and b.cache.timer)
block.on.focus(b, { focused = false })
assert(stopped and not b.cache.timer)
stopped = false
block.on.focus(b, { focused = true })
assert(b.cache.timer)
press("3")
assert(b.state.view == "month")
rows = { interval(1, "task:New") }
block.on.focus(b, { focused = true })
assert(stopped and not b.cache.timer and b.cache.selected == 1 and b.state.taskKey == "task:New")
local commands = {}
rex.exec = function(argv)
	table.insert(commands, table.concat(argv, " "))
	if argv[2] == "stop" then rows = {} end
	return { ok = true, stdout = "fixture" }
end
local answer
function b:input(opts)
	assert(opts.title == "New task")
	return answer
end
press("n")
answer = "  "
press("n")
assert(#commands == 0)
answer = "  Research 2s  "
press("n")
assert(table.concat(commands, ";") == "timew start task:Research 2s;timew export")
commands = {}
press("enter")
assert(table.concat(commands, ";") == "timew start task:New;timew export")
commands = {}
rows = { { id = 1, start = "20270101T043000Z", tags = { "task:original" } } }
block.on.focus(b, { focused = true })
press("enter")
rows[1].tags = { "task:other" }
press("s")
assert(b.cache.data.active.task.name == "other")
press("s")
assert(table.concat(commands, ";") ==
	"timew export;timew export @1;timew export;timew export @1;timew stop;timew export")
os.time = realTime

-- Bootstrap only when the named session is absent, waiting for Rex to create it.
local sessions, sleeps = {}, 0
rex.args = { bootstrap = true }
rex.call = function(method)
	assert(method == "session.list")
	return { sessions = sessions }
end
rex.sleep = function()
	sleeps = sleeps + 1
	sessions[1] = { label = "quick-terminal" }
end
package.loaded.quick_terminal = function() toggles = toggles + 1; return true end
dofile("config/rex/dashboard.lua")
dofile("config/rex/dashboard.lua")
assert(toggles == 3 and sleeps == 1)

-- Don't toggle the wrong Mac when stale, remote or ambiguous clients are present.
local toggle = dofile("config/rex/quick_terminal.lua")
local function client(id, label, state, transport)
	return {
		client_id = id, connection_state = state or "connected",
		principal = { transport = transport or "unix" },
		info = { label = label, kind = "app", platform = "macos" },
	}
end
local clients = { client("old", "Mac", "disconnected"), client("remote", "Mac", "connected", "tcp") }
local target, calls = nil, 0
local getenv = os.getenv
os.getenv = function(name)
	assert(name == "REX_CLIENT")
	return target
end
rex.call = function(method, args)
	if method == "client.list" then return { clients = clients } end
	assert(method == "client.perform" and args.action == "client.quick_terminal.toggle")
	calls = calls + 1
	return args.client_id
end
assert(not toggle())
clients[3] = client("local", "Mac")
assert(toggle() == "local")
clients[4] = client("other", "Studio")
assert(not toggle())
target = "other"
assert(toggle() == "other")
target = "Mac"
assert(toggle() == "local")
clients[4].info.label = "Mac"
assert(not toggle())
target = "absent"
assert(not toggle() and calls == 3)
os.getenv = getenv

-- A failed toggle must surface immediately. A delayed, missing session times out.
sessions, sleeps = {}, 0
rex.call = function() return { sessions = sessions } end
rex.sleep = function() sleeps = sleeps + 1 end
package.loaded.quick_terminal = function() return nil, "offline" end
local ok, err = pcall(dofile, "config/rex/dashboard.lua")
assert(not ok and err:find("offline") and sleeps == 0)
package.loaded.quick_terminal = function() return true end
ok, err = pcall(dofile, "config/rex/dashboard.lua")
assert(not ok and err:find("did not open") and sleeps == 20)
