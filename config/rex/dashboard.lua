local toggle = require("quick_terminal")
if rex.args.bootstrap then
	local function exists()
		for _, session in ipairs(assert(rex.call("session.list")).sessions) do
			if session.label == "quick-terminal" then return true end
		end
	end
	if exists() then return end
	-- Let Rex create its own Quick Terminal session, including the base shell.
	assert(toggle())
	for _ = 1, 20 do
		if exists() then
			print("created")
			return
		end
		rex.sleep(0.05)
	end
	error("Quick Terminal did not open within one second")
end

local session = assert(rex.session.view())
assert(session.label == "quick-terminal" and #session.windows == 1, "Expected the Quick Terminal session")
local window = session.windows[1]
if rex.args.dismiss then
	assert(toggle())
	return
end
local flavor = "local.timewarrior.dashboard"
local view = rex.args.view
assert(not view or view == "day" or view == "week" or view == "month", "Unknown Timewarrior report")

local dashboard
for _, layer in ipairs(window.layers) do
	for _, block in ipairs(layer.blocks) do
		if block.flavor == flavor then dashboard = block.block_id end
	end
end

if not rex.args.opened then assert(toggle()) end
if not dashboard then
	assert(rex.session.new_layer({
		bounds = { 0, 0, 1, 1 }, focus = true,
		layout = rex.layout.block({ flavor = flavor, options = { quick = true, view = view or "week" } }),
	}))
else
	assert(rex.session.focus_block({ block_id = dashboard }))
	if view then
		assert(rex.block.call("local.timewarrior", view, { block_id = dashboard }))
	end
end
