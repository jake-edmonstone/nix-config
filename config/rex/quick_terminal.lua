-- A server may also have remote clients. Only toggle its local Mac panel.
return function()
	local clients, err = rex.call("client.list")
	if not clients then return nil, err end
	for _, client in ipairs(clients.clients) do
		local info = client.info
		if info and info.kind == "app" and info.platform == "macos" and client.principal.transport == "unix" then
			return rex.call("client.perform", {
				client_id = client.client_id,
				action = "client.quick_terminal.toggle",
			})
		end
	end
	return nil, "No local Rex Mac client"
end
