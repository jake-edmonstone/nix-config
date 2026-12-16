rex.set("resume.trust.lazygit", {
	command = { "lazygit" },
	detect = true,
})

-- TODO: revisit this rule when Neovim supports OSC 7577 natively (see TECH_DEBT.md).
local state = os.getenv("XDG_STATE_HOME") or "~/.local/state"
rex.set("resume.trust.nvim", {
	command = { "nvim", "-S", rex.match.under(state .. "/nvim/osc7577") },
})
rex.set("resume.trust.nvim-old", {
	command = { "nvim-old", "-S", rex.match.under(state .. "/nvim-old/osc7577") },
})

-- TODO: replace the focus-history workaround with a native last-session action (see TECH_DEBT.md).
rex.action({
	name = "last_session",
	title = "Switch to Last Session",
	run = function()
		local current = rex.session.view()
		if not current or not current.session_id then
			return
		end
		local previous = rex.call("focus_history.reverse", { not_session_id = current.session_id })
		if previous.session_id then
			rex.client.queue("session.select", { session_id = previous.session_id })
		end
	end,
})

-- Native Rex sessions, tabs and panes.
rex.bind("ctrl+p", "client.tab.previous")
rex.bind("ctrl+n", "client.tab.next")
rex.bind("ctrl+b>p", "client.tab.previous")
rex.bind("ctrl+b>n", "client.tab.next")
rex.bind("ctrl+b>c", "client.tab.new")
rex.bind("ctrl+b>shift+\\", "pane.split", { direction = "right" })
rex.bind("ctrl+b>-", "pane.split", { direction = "down" })
rex.bind("ctrl+b>s", "session.switch")
rex.bind("ctrl+b>shift+l", "last_session")
rex.bind("ctrl+b>w", "pane.new_floating")
rex.bind("ctrl+b>z", "pane.zoom")
rex.bind("ctrl+b>[", "pane.copy_mode.enter")
-- Use Rex's native close and activity-based confirmation.
rex.bind("ctrl+b>x", "client.close")
rex.bind("ctrl+b>r", "client.config.reload")
rex.bind("ctrl+b>ctrl+b", "pane.send_key", { key = "ctrl+b" })
for index = 1, 9 do
	rex.bind("ctrl+b>" .. index, "client.tab.goto", { index = index })
end
