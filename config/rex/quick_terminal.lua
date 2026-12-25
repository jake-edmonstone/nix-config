-- Match new-assignment's local client policy even when the server has remote clients.
return function()
	local clients, err = rex.call("client.list")
	if not clients then return nil, err end
	local target = os.getenv("REX_CLIENT") or ""
	local selected
	for _, client in ipairs(clients.clients) do
		local info = client.info
		if client.connection_state == "connected" and info and info.kind == "app" and info.platform == "macos"
			and client.principal and client.principal.transport == "unix"
			and (target == "" or client.client_id == target or info.label == target) then
			if selected then return nil, "Multiple local Rex Mac clients match" end
			selected = client.client_id
		end
	end
	if not selected then return nil, "No matching connected local Rex Mac client" end
	return rex.call("client.perform", {
		client_id = selected,
		action = "client.quick_terminal.toggle",
	})
end
