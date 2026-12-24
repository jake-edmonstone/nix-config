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
local function tick(self)
	self.cache.summary = nil
	self:redraw()
end

-- Idle dashboards only need a redraw when the local calendar changes.
local function midnight(self)
	local now = os.time()
	local d = os.date("*t", now)
	local tomorrow = os.time({ year = d.year, month = d.month, day = d.day + 1, hour = 0 })
	self:after(tomorrow - now, function(block)
		tick(block)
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
	if not data then return false end
	cache.data, cache.summary, cache.click = data, nil, nil
	cache.nameWidth = 0
	for _, task in ipairs(data.tasks) do
		local marker = data.active and data.active.task == task and 2 or 0
		cache.nameWidth = math.max(cache.nameWidth, rex.text.width(task.name) + marker)
	end
	selectTask(self, data.byKey[self.state.taskKey] or data.tasks[1])
	if not data.active then
		stopTick(cache)
	elseif not cache.timer then
		cache.timer = self:every(1, tick)
	end
	return true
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
	self.cache.field = nil
	self.state.taskKey, self.state.offset = nil, 0
	refresh(self)
end

local views = { "day", "week", "month" }
local function selectReport(self, view)
	self.state.view, self.state.offset = view, 0
	self.cache.summary, self.cache.field, self.cache.click = nil, nil, nil
	self:redraw()
end

local function key(self, event)
	local k, state, cache = event.key, self.state, self.cache
	cache.click = nil
	if cache.field then
		if k == "esc" then
			cache.field, cache.error = nil, nil
		elseif k == "enter" then
			local name = cache.field.text:match("^%s*(.-)%s*$")
			-- Prefix names so Timewarrior never parses them as dates or filters.
			if name ~= "" then change(self, "start", "task:" .. name) end
		else
			cache.field:key(event)
		end
		return
	end
	if k == "q" or k == "esc" then
		if not self.options.quick then return self:close() end
		local hidden, err = require("quick_terminal")()
		if not hidden then cache.error = tostring(err or "Could not hide Quick Terminal") end
		return
	end
	if k == "r" then return refresh(self) end
	if not cache.data then return end
	local tasks = cache.data.tasks
	local view = views[tonumber(k)]
	if view then
		selectReport(self, view)
	elseif k == "h" or k == "l" then
		state.offset = math.min(0, state.offset + (k == "h" and -1 or 1))
		cache.summary = nil
	elseif k == "j" or k == "k" or k == "down" or k == "up" then
		local delta = (k == "j" or k == "down") and 1 or -1
		selectTask(self, tasks[math.max(1, math.min(#tasks, cache.selected + delta))])
	elseif k == "n" then
		cache.field = rex.tui.field({})
	elseif k == "s" then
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
	elseif k == "enter" then
		-- Timewarrior renumbers intervals on every write. Never reuse a stale ID.
		local chosen = tasks[cache.selected]
		if not refresh(self) then return end
		local active = cache.data.active
		if chosen then
			local task = cache.data.byKey[chosen.key]
			if task and not (active and active.task == task) then
				-- Start dashboard tags fresh; continue preserves legacy tags that
				-- Timewarrior might otherwise interpret as dates or filters.
				if task.tag then change(self, "start", task.tag)
				else change(self, "continue", "@" .. task.id) end
			end
		end
	end
end

local function mouse(self, event)
	local cache = self.cache
	if cache.field or not cache.data or not cache.footer then return end
	if event.kind == "wheel" and event.dy and event.dy ~= 0 then
		return key(self, { key = event.dy > 0 and "j" or "k" })
	end
	if event.kind ~= "press" or event.button ~= "left" then return end
	local previous = cache.click
	cache.click = nil
	local action = cache.footer:at(event.x, event.y) or cache.periods:at(event.x, event.y)
	if action then return key(self, { key = action }) end
	local task = cache.rows[event.y]
	if not task then return end
	selectTask(self, task)
	local now = os.clock()
	if previous and previous.task == task and previous.y == event.y and now - previous.time <= 0.4 then
		return key(self, { key = "enter" })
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
	cache.footer, cache.rows = nil, {}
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
	if cache.field then
		last:field(cache.field)
	else
		cache.footer = last:hints({
			{ key = "n", label = "new" }, { key = "enter", label = "start" }, { key = "s", label = "stop" },
			{ key = "h", label = "prev" }, { key = "l", label = "next" },
			{ key = "r", label = "refresh" }, { key = "q", label = "close" },
		})
	end
end

local reports = {}
for _, view in ipairs(views) do
	reports[view] = {
		run = function(self)
			selectReport(self, view)
			return {}
		end,
	}
end

rex.block_type({
	name = "local.timewarrior.dashboard",
	methods = reports,
	title = "Timewarrior",
	create = function(self)
		self.state.view = self.state.view or self.options.view or "week"
		self.state.offset = self.state.offset or 0
		midnight(self)
		refresh(self)
	end,
	key = key,
	on = {
		mouse = mouse,
		focus = function(self, event)
			if event.focused then refresh(self) else stopTick(self.cache) end
		end,
		paste = function(self, event)
			local field = self.cache.field
			if field then field:insert((event.text:gsub("[\r\n\t]+", " "))) end
		end,
	},
	draw = draw,
})
