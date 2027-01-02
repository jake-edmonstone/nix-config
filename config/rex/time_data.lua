local M = {}
local weekdays = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }

-- Timewarrior stores UTC; calendar buckets belong to the local start date.
local function timestamp(text)
	local iso = text:gsub("^(%d%d%d%d)(%d%d)(%d%d)T(%d%d)(%d%d)(%d%d)Z$", "%1-%2-%3T%4:%5:%6Z")
	return assert(rex.time.parse(iso))
end

function M.read(rows)
	local data = { tasks = {}, byKey = {}, days = {} }
	-- Reverse chronological order puts the most recently used tasks first.
	for i = #rows, 1, -1 do
		local row = rows[i]
		local start = timestamp(row.start)
		local date = os.date("%Y-%m-%d", start)
		local tags = row.tags or {}
		assert(#tags == 1 and tags[1]:match("^task:.+"), "Expected one dashboard task per interval")
		local key = tags[1]
		local task = data.byKey[key]
		if not task then
			task = { name = key:sub(6), key = key, index = #data.tasks + 1 }
			data.byKey[key] = task
			data.tasks[task.index] = task
		end
		if row["end"] then
			local day = data.days[date] or {}
			day[key] = (day[key] or 0) + timestamp(row["end"]) - start
			data.days[date] = day
		else
			data.active = { start = start, task = task, date = date }
		end
	end
	return data
end

-- Normalize at local noon rather than stepping by 86400 across DST changes.
local function dateAt(year, month, day)
	return os.time({ year = year, month = month, day = day, hour = 12 })
end

function M.summary(data, now, view, offset)
	local d = os.date("*t", now)
	local y, m, day = d.year, d.month, d.day
	local monday = day - (d.wday + 5) % 7
	local active = data.active
	local function total(date, tasks)
		local sum = 0
		local function add(key, seconds)
			sum = sum + seconds
			if tasks then tasks[key] = (tasks[key] or 0) + seconds end
		end
		for key, seconds in pairs(data.days[date] or {}) do add(key, seconds) end
		if active and active.date == date then add(active.task.key, math.max(0, now - active.start)) end
		return sum
	end
	local function range(month, first, count, tasks)
		local sum = 0
		for i = first, first + count - 1 do
			sum = sum + total(os.date("%Y-%m-%d", dateAt(y, month, i)), tasks)
		end
		return sum
	end
	local result = {
		day = total(os.date("%Y-%m-%d", now)),
		week = range(m, monday, 7),
		month = range(m, 1, day),
		bars = {}, totals = {}, sum = 0, peak = 1,
	}
	local totals = result.totals
	local function bar(label, seconds)
		table.insert(result.bars, { label = label, seconds = seconds })
		result.sum = result.sum + seconds
		result.peak = math.max(result.peak, seconds)
	end
	if view == "month" then
		m = m + offset
		result.label = os.date("%B %Y", dateAt(y, m, 1))
		local last = tonumber(os.date("%d", dateAt(y, m + 1, 0)))
		for i = 1, last, 7 do
			local count = math.min(7, last - i + 1)
			bar(string.format("%02d-%02d", i, i + count - 1), range(m, i, count, totals))
		end
	elseif view == "day" then
		result.label = os.date("%d %b %Y", dateAt(y, m, day + offset))
		bar("Day", range(m, day + offset, 1, totals))
	else
		monday = monday + offset * 7
		result.label = os.date("Week of %d %b %Y", dateAt(y, m, monday))
		for i = monday, monday + 6 do
			bar(weekdays[i - monday + 1], range(m, i, 1, totals))
		end
	end
	return result
end

return M
