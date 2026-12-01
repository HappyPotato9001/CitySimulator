--!strict
--[[
	Optional release telemetry (Stage 6.4).
	Strictly gated behind ReleaseConfig.ENABLE_ANALYTICS (default OFF).
	Records no personal data and no save/DataStore events; stamps VERSION only.
]]

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)

local ReleaseAnalytics = {}

local observed: { [Player]: { [string]: boolean } } = setmetatable({}, { __mode = "k" }) :: any
local joined: { [Player]: number } = {}
local initialized = false

function ReleaseAnalytics.record(player: Player?, eventName: string, once: boolean, value: number?)
	if not ReleaseConfig.ENABLE_ANALYTICS or not player then
		return
	end
	if once then
		local seen = observed[player]
		if not seen then
			seen = {}
			observed[player] = seen
		end
		if seen[eventName] then
			return
		end
		seen[eventName] = true
	end
	task.spawn(function()
		pcall(function()
			AnalyticsService:LogCustomEvent(player, eventName, value or 1, {
				[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = ReleaseConfig.VERSION,
			})
		end)
	end)
end

function ReleaseAnalytics.recordServerError(context: string)
	if not ReleaseConfig.ENABLE_ANALYTICS then
		return
	end
	local owner = Players:GetPlayers()[1]
	if not owner then
		return
	end
	task.spawn(function()
		pcall(function()
			AnalyticsService:LogCustomEvent(owner, "ServerError", 1, {
				[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = ReleaseConfig.VERSION,
				[Enum.AnalyticsCustomFieldKeys.CustomField02.Name] = string.sub(context, 1, 40),
			})
		end)
	end)
end

function ReleaseAnalytics.init()
	if initialized or not ReleaseConfig.ENABLE_ANALYTICS then
		return
	end
	initialized = true
	local function onJoin(player: Player)
		joined[player] = os.clock()
	end
	Players.PlayerAdded:Connect(onJoin)
	for _, player in Players:GetPlayers() do
		onJoin(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local startedAt = joined[player]
		if startedAt then
			ReleaseAnalytics.record(player, "SessionSeconds", true, math.max(0, math.floor(os.clock() - startedAt)))
		end
		joined[player] = nil
	end)
end

return ReleaseAnalytics
