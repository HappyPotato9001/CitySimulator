--!strict
-- Server-only filtering for player-authored text that can be shown to others.
local TextService = game:GetService("TextService")

local TextFilteringService = {}

function TextFilteringService.filterPublicName(player: Player, rawName: any, maxLength: number): (string?, string?)
	if typeof(rawName) ~= "string" then
		return nil, "Enter a valid name"
	end
	local name = string.match(rawName, "^%s*(.-)%s*$") or ""
	local nameLength = utf8.len(name)
	if not nameLength or nameLength < 1 or nameLength > maxLength then
		return nil, string.format("Name must be between 1 and %d characters", maxLength)
	end

	local ok, filteredOrError = pcall(function()
		local result = TextService:FilterStringAsync(name, player.UserId)
		return result:GetNonChatStringForBroadcastAsync()
	end)
	if not ok or typeof(filteredOrError) ~= "string" then
		warn("[TextFilteringService] Roblox text filtering failed for player", player.UserId)
		return nil, "Roblox could not check that name. Please try again."
	end

	local filteredName = string.match(filteredOrError, "^%s*(.-)%s*$") or ""
	local filteredLength = utf8.len(filteredName)
	if not filteredLength or filteredLength < 1 or filteredLength > maxLength then
		return nil, "That name cannot be used. Please try another."
	end
	return filteredName, nil
end

return TextFilteringService
