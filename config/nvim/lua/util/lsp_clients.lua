-- LspDetach fires before the departing client disappears from get_clients().
return function(ev)
  local clients = vim.lsp.get_clients({ bufnr = ev.buf })
  if ev.event == "LspAttach" then return clients end
  return vim.tbl_filter(function(client) return client.id ~= ev.data.client_id end, clients)
end
