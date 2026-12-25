-- Append to the runtime ftplugin's cleanup without overriding its commands.
return function(command)
  local undo = vim.b.undo_ftplugin
  vim.b.undo_ftplugin = undo and undo .. " | " .. command or command
end
