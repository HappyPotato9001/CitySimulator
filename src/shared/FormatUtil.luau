--!strict
--[[
	Consistent number / money formatting for HUD and panels.
]]

local FormatUtil = {}

function FormatUtil.money(n: number): string
	if n ~= n or n == math.huge or n == -math.huge then
		return "$0"
	end
	local sign = if n < 0 then "-" else ""
	n = math.abs(math.floor(n + 0.5))
	local s = tostring(n)
	local result = ""
	while #s > 3 do
		result = "," .. string.sub(s, -3) .. result
		s = string.sub(s, 1, -4)
	end
	return sign .. "$" .. s .. result
end

function FormatUtil.signedMoney(n: number): string
	if n ~= n then
		return "+$0"
	end
	local v = math.floor(n + (if n >= 0 then 0.5 else -0.5))
	if v >= 0 then
		return "+" .. FormatUtil.money(v)
	end
	return FormatUtil.money(v)
end

function FormatUtil.compact(n: number): string
	n = math.floor(n + 0.5)
	local sign = if n < 0 then "-" else ""
	n = math.abs(n)
	if n >= 1_000_000 then
		return sign .. string.format("%.1fM", n / 1_000_000)
	elseif n >= 10_000 then
		return sign .. string.format("%.1fK", n / 1000)
	end
	return sign .. tostring(n)
end

function FormatUtil.percent(n: number): string
	return string.format("%d%%", math.floor(math.clamp(n, 0, 100) + 0.5))
end

function FormatUtil.day(n: number): string
	return string.format("Day %d", math.floor(n))
end

return FormatUtil
