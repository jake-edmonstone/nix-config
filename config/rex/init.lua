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

rex.bind("cmd+l", "last_session")
