--!strict
local SaveUiRules = {}

export type SaveStatusInput = {
	isOwner: boolean?,
	saving: boolean?,
	dirty: boolean?,
	lastSaveOk: boolean?,
	lastSaveAt: number?,
}

export type QuickSaveState = {
	visible: boolean,
	label: string,
	tone: "primary" | "default" | "danger",
	enabled: boolean,
	statusText: string,
}

function SaveUiRules.quickSaveState(status: SaveStatusInput?, inFlight: boolean?): QuickSaveState
	if not status or status.isOwner ~= true then
		return {
			visible = false,
			label = "Save",
			tone = "default",
			enabled = false,
			statusText = "Guest · View",
		}
	end
	if inFlight == true or status.saving == true then
		return {
			visible = true,
			label = "Saving…",
			tone = "default",
			enabled = false,
			statusText = "Host · Saving…",
		}
	end
	if status.lastSaveOk == false then
		return {
			visible = true,
			label = "Retry",
			tone = "danger",
			enabled = true,
			statusText = "Host · Save error",
		}
	end
	if status.dirty == true then
		return {
			visible = true,
			label = "Save ●",
			tone = "primary",
			enabled = true,
			statusText = "Host · Unsaved",
		}
	end
	if status.lastSaveAt ~= nil then
		return {
			visible = true,
			label = "Saved ✓",
			tone = "default",
			enabled = true,
			statusText = "Host · Saved",
		}
	end
	return {
		visible = true,
		label = "Save",
		tone = "default",
		enabled = true,
		statusText = "Host · Ready",
	}
end

function SaveUiRules.canManualSave(
	isOwner: boolean,
	inFlight: boolean,
	now: number,
	lastManualSuccessAt: number,
	cooldownSeconds: number?
): (boolean, string?)
	local cooldown = cooldownSeconds or 5
	if not isOwner then
		return false, "Only the city host can save this city."
	end
	if inFlight then
		return false, "Already saving your city…"
	end
	if lastManualSuccessAt > 0 and (now - lastManualSuccessAt) < cooldown then
		return false, "Your city was just saved!"
	end
	return true, nil
end

return table.freeze(SaveUiRules)
