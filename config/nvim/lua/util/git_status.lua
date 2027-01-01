local M = {}

local conflicts = { DD = true, AU = true, UD = true, UA = true, DU = true, AA = true, UU = true }

function M.is_conflict(code) return conflicts[code] == true end

function M.entries(output)
  local fields = output:gmatch("([^%z]+)%z")
  return function()
    local record = fields()
    if not record then return end
    local status = record:sub(1, 2)
    -- Porcelain -z puts the destination first, then the old path.
    if status:find("[RC]") then fields() end
    return status, record:sub(4)
  end
end

function M.staging(status)
  if M.is_conflict(status) then return false, true end
  local index = status:sub(1, 1)
  return index ~= " " and index ~= "?", status:sub(2, 2) ~= " "
end

return M
