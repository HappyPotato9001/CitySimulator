--!strict
-- Pure state and bounded dwell helpers for feature-flagged living neighborhood routines.
local CitizenRoutineRules = {}

export type RoutinePhase = "Outbound" | "Dwelling" | "Returning" | "Complete"

CitizenRoutineRules.MAX_ROUTINE_PLANS_PER_TICK = 4

function CitizenRoutineRules.dwellDuration(purpose: string, seed: number): number
	local offset = math.floor(math.abs(seed)) % 9
	if purpose == "Work" then
		return 18 + offset
	elseif purpose == "School" then
		return 16 + offset
	elseif purpose == "Shop" then
		return 12 + offset
	elseif purpose == "Recreation" then
		return 10 + (offset % 7)
	end
	return 12 + (offset % 5)
end

function CitizenRoutineRules.dwellLabel(purpose: string, destinationLabel: string, remainingSeconds: number): string
	local secs = math.max(0, math.ceil(remainingSeconds))
	local verb = if purpose == "Work"
		then "Working at "
		elseif purpose == "School" then "Studying at "
		elseif purpose == "Shop" then "Shopping at "
		elseif purpose == "Recreation" then "Relaxing at "
		else "Visiting "
	return string.format("%s%s · %ds left", verb, destinationLabel, secs)
end

function CitizenRoutineRules.nextPhase(phase: RoutinePhase, hasHomeReturn: boolean): RoutinePhase
	if phase == "Outbound" then
		return if hasHomeReturn then "Dwelling" else "Complete"
	elseif phase == "Dwelling" then
		return if hasHomeReturn then "Returning" else "Complete"
	elseif phase == "Returning" then
		return "Complete"
	end
	return "Complete"
end

return table.freeze(CitizenRoutineRules)
