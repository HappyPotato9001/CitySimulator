--!strict
local CityTripRules = {}

export type Mode = "Walk" | "Drive" | "Bus" | "Train" | "Bus + train" | "Train + bus"
export type Estimate = { mode: Mode, travel: number, wait: number }

function CityTripRules.best(estimates: { Estimate }): (number?, string)
	local best: number? = nil
	local seconds = math.huge
	for index, estimate in estimates do
		local total = estimate.travel + estimate.wait
		if estimate.travel >= 0 and estimate.wait >= 0 and total < seconds then
			seconds = total
			best = index
		end
	end
	if not best then
		return nil, "No connected route to this destination."
	end
	local estimate = estimates[best]
	return best,
		string.format(
			"%s was quickest of %d connected routes. About %ds, including %ds waiting.",
			estimate.mode,
			#estimates,
			math.ceil(seconds),
			math.ceil(estimate.wait)
		)
end

return CityTripRules
