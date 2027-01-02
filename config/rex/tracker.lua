local model = require("time_data")
local config = require("time_config")
local accent = rex.tui.style({ fg = config.purple, bold = true })
local green = rex.tui.style({ fg = config.green })
local muted = rex.tui.style({ fg = config.comment })
local warning = rex.tui.style({ fg = config.red })

local function timew(self, ...)
	local result, err = rex.exec({ config.timew, ... }, { timeout = 3 })
	if result and result.ok then return result.stdout end
	local message = err or (result and result.stderr) or ""
	self.cache.error = message:match("[^\r\n]+") or "Timewarrior failed. Press r to retry."
end

-- Recompute elapsed time from the cached intervals, not a timew export per second.
local function redrawReport(self)
	self.cache.summary = nil
	self:redraw()
end

-- Idle dashboards only need a redraw when the local calendar changes.
local function midnight(self)
	local now = os.time()
	local d = os.date("*t", now)
	local tomorrow = os.time({ year = d.year, month = d.month, day = d.day + 1, hour = 0 })
	self:after(tomorrow - now, function(block)
		redrawReport(block)
		midnight(block)
	end)
end

local function selectTask(self, task)
	self.state.taskKey = task and task.key
	self.cache.selected = task and task.index or 1
end

local function read(self, ...)
	local output = timew(self, "export", ...)
	if not output then return end
	local ok, data = pcall(function() return model.read(rex.json.decode(output)) end)
	if ok then return data end
	self.cache.error = "Cannot read Timewarrior history: " .. tostring(data)
end

local function stopTick(cache)
	if cache.timer then
		cache.timer:stop()
		cache.timer = nil
	end
end

local function refresh(self)
	local cache = self.cache
	cache.error = nil
	local data = read(self)
	if not data then return end
	cache.data, cache.click = data, nil
	cache.nameWidth = 0
	for _, task in ipairs(data.tasks) do
		local marker = data.active and data.active.task == task and 2 or 0
		cache.nameWidth = math.max(cache.nameWidth, rex.text.width(task.name) + marker)
	end
	selectTask(self, data.byKey[self.state.taskKey] or data.tasks[1])
	if not data.active then
		stopTick(cache)
	elseif not cache.timer then
		cache.timer = self:every(1, redrawReport)
	end
	redrawReport(self)
end

local function summary(self)
	local cache, state = self.cache, self.state
	if not cache.summary then
		cache.summary = model.summary(cache.data, os.time(), state.view, state.offset)
	end
	return cache.summary
end

local function change(self, command, arg)
	local output = timew(self, command, arg)
	if not output then return end
	self.state.taskKey, self.state.offset = nil, 0
	refresh(self)
end

local views = { "day", "week", "month" }
local function selectReport(self, view)
	self.state.view, self.state.offset = view, 0
	redrawReport(self)
end

local function newTask(self)
	local name = self:input({ title = "New task" })
	if not name then return end
	name = name:match("^%s*(.-)%s*$")
	-- Prefix names so Timewarrior never parses them as dates or filters.
	if name ~= "" then change(self, "start", "task:" .. name) end
end

local function close(self)
	if not self.options.quick then return self:close() end
	local hidden, err = require("quick_terminal")()
	if not hidden then self.cache.error = tostring(err or "Could not hide Quick Terminal") end
end

local function shift(self, delta)
	self.state.offset = math.min(0, self.state.offset + delta)
	redrawReport(self)
end

local function move(self, delta)
	local tasks = self.cache.data.tasks
	selectTask(self, tasks[math.max(1, math.min(#tasks, self.cache.selected + delta))])
end

local function stop(self)
	local cache = self.cache
	-- Only stop the interval shown, even if another client switched tasks.
	local before = cache.data.active
	if not before then return refresh(self) end
	local latest = read(self, "@1")
	local active = latest and latest.active
	if active and active.start == before.start and active.task.key == before.task.key then
		change(self, "stop")
	else
		refresh(self)
	end
end

local function start(self)
	local data = self.cache.data
	local task = data.tasks[self.cache.selected]
	if task and not (data.active and data.active.task == task) then change(self, "start", task.key) end
end

local methods = {}
local function action(name, title, keys, run, hint)
	methods[name] = {
		title = title, keys = keys, hint = hint,
		run = function(self)
			self.cache.click = nil
			if self.cache.data or run == refresh or run == close then run(self) end
			return {}
		end,
	}
end

for i, view in ipairs(views) do
	action(view, "Show " .. view, { tostring(i) }, function(self) selectReport(self, view) end)
end
action("new_task", "New task", { "n" }, newTask, "new")
action("start_task", "Start selected task", { "enter" }, start, "start")
action("stop_task", "Stop tracking", { "s" }, stop, "stop")
action("previous_period", "Previous period", { "h" }, function(self) shift(self, -1) end, "prev")
action("next_period", "Next period", { "l" }, function(self) shift(self, 1) end, "next")
action("previous_task", "Previous task", { "k", "up" }, function(self) move(self, -1) end)
action("next_task", "Next task", { "j", "down" }, function(self) move(self, 1) end)
action("refresh", "Refresh", { "r" }, refresh, "refresh")
action("dismiss", "Close dashboard", { "q", "esc" }, close, "close")

local function mouse(self, event)
	local cache = self.cache
	if not cache.data or not cache.periods then return end
	if event.kind == "wheel" and event.dy and event.dy ~= 0 then
		cache.click = nil
		return move(self, event.dy > 0 and 1 or -1)
	end
	if event.kind ~= "press" or event.button ~= "left" then return end
	local previous = cache.click
	cache.click = nil
	local period = cache.periods:at(event.x, event.y)
	local view = views[tonumber(period)]
	if view then return selectReport(self, view) end
	local task = cache.rows[event.y]
	if not task then return end
	selectTask(self, task)
	local now = os.clock()
	if previous and previous.task == task and previous.y == event.y and now - previous.time <= 0.4 then
		return start(self)
	end
	cache.click = { task = task, y = event.y, time = now }
end

local function duration(seconds)
	seconds = math.max(0, math.floor(seconds))
	local h, m, s = math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60
	if h > 0 then return string.format("%dh %02dm %02ds", h, m, s) end
	if m > 0 then return string.format("%dm %02ds", m, s) end
	return s .. "s"
end

local function draw(self, frame)
	local cache = self.cache
	cache.periods, cache.rows = nil, {}
	if not cache.data then
		frame:print(1, 1, warning(cache.error or "Loading..."))
		return
	end
	local report, active = summary(self), cache.data.active
	local width, height = frame.width, frame.height
	if width < 35 or height < 10 then
		frame:print(1, 1, "Enlarge pane or press q")
		return
	end
	local timeX = width - 12
	local labels = frame:cut_left(timeX - 2)
	local function elapsed(seconds)
		return string.format("%12s", duration(seconds))
	end
	local function row(y, left, right)
		labels:print(2, y, left)
		frame:print(timeX, y, right)
	end
	row(1, active and green("● " .. active.task.name) or muted("Not tracking"),
		active and green(elapsed(os.time() - active.start)) or "")
	local function period(k, label, seconds)
		return { key = k, label = width >= 64 and label .. " " .. duration(seconds) or label }
	end
	local _, body = frame:cut_top(2)
	cache.periods = body:cut_top(1):hints({
		period("1", "Today", report.day), period("2", "Week", report.week), period("3", "Month", report.month),
	})
	row(5, accent(report.label), accent(elapsed(report.sum)))
	local y = 6
	if height >= #report.bars + 12 then
		for _, bar in ipairs(report.bars) do
			local size = math.floor((timeX - 11) * bar.seconds / report.peak + 0.5)
			row(y, bar.label, elapsed(bar.seconds))
			frame:print(9, y, green(string.rep("█", size)))
			y = y + 1
		end
	end
	local count = height - y - 3
	local first = math.max(1, cache.selected - count + 1)
	local tasks = cache.data.tasks
	-- Clip long names in terminal cells, leaving the chart and durations intact.
	-- Names start at column 4. Leave two blank cells before the bars.
	local barX = width >= 56 and report.sum > 0 and math.min(cache.nameWidth + 6, math.floor(width * 0.3))
	local names = barX and frame:cut_left(barX - 3) or labels
	if #tasks == 0 then frame:print(2, y + 1, "Press n to start a new task") end
	for i = first, math.min(#tasks, first + count - 1) do
		local task = tasks[i]
		local name = active and active.task == task and "● " .. task.name or task.name
		local line = y + 1 + i - first
		local seconds = report.totals[task.key] or 0
		names:print(2, line, i == cache.selected and accent("▎ " .. name) or "  " .. name)
		frame:print(timeX, line, elapsed(seconds))
		if barX and seconds > 0 then
			local share = seconds / report.sum
			local size = math.max(1, math.floor((timeX - barX - 8) * share + 0.5))
			local percent = share < 0.01 and " <1%" or string.format("%3d%%", math.floor(100 * share + 0.5))
			frame:print(barX, line, accent(string.rep("█", size)))
			frame:print(timeX - 6, line, percent)
		end
		cache.rows[line] = task
	end
	local _, footer = frame:cut_top(height - 2)
	if cache.error then footer:print(1, 1, warning(cache.error)) end
	local _, last = footer:cut_top(1)
	last:hints()
end

rex.block_type({
	name = "local.timewarrior.dashboard",
	methods = methods,
	title = "Timewarrior",
	create = function(self)
		self.state.view = self.state.view or self.options.view or "week"
		self.state.offset = self.state.offset or 0
		midnight(self)
		refresh(self)
	end,
	on = {
		mouse = mouse,
		focus = function(self, event)
			if event.focused then refresh(self) else stopTick(self.cache) end
		end,
	},
	draw = draw,
})
