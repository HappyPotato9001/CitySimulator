--!strict
--[[
	Lightweight leveled logging utility.
	Debug and verbose info logs are gated to Roblox Studio; warnings/errors remain visible.
]]

local RunService = game:GetService("RunService")

local Log = {}

function Log.debug(...: any)
	if RunService:IsStudio() then
		print(...)
	end
end

function Log.info(...: any)
	if RunService:IsStudio() then
		print(...)
	end
end

function Log.warn(...: any)
	warn(...)
end

function Log.error(...: any)
	warn(...)
end

return table.freeze(Log)
