local SaveUiRules = require("../src/shared/SaveUiRules")
local SaveConfig = require("../src/shared/SaveConfig")

-- 1) Autosave interval tuned to 45s
assert(SaveConfig.AUTOSAVE_INTERVAL == 45, "Expected 45s autosave interval")

-- 2) Guest / nil status hides quick save button
do
	local stNil = SaveUiRules.quickSaveState(nil, false)
	assert(not stNil.visible and not stNil.enabled and stNil.statusText == "Guest · View")

	local stGuest = SaveUiRules.quickSaveState({ isOwner = false, dirty = true }, false)
	assert(not stGuest.visible and not stGuest.enabled and stGuest.statusText == "Guest · View")
end

-- 3) Owner states: ready, dirty, saving, inFlight override, saved, error
do
	local ready = SaveUiRules.quickSaveState({ isOwner = true }, false)
	assert(ready.visible and ready.enabled and ready.label == "Save" and ready.tone == "default")
	assert(ready.statusText == "Host · Ready")

	local dirty = SaveUiRules.quickSaveState({ isOwner = true, dirty = true, lastSaveOk = true }, false)
	assert(dirty.visible and dirty.enabled and dirty.label == "Save ●" and dirty.tone == "primary")
	assert(dirty.statusText == "Host · Unsaved")

	local saving = SaveUiRules.quickSaveState({ isOwner = true, saving = true, dirty = true }, false)
	assert(
		saving.visible
			and not saving.enabled
			and saving.label == "Saving…"
			and saving.statusText == "Host · Saving…"
	)

	local inFlight = SaveUiRules.quickSaveState({ isOwner = true, saving = false, lastSaveAt = 100 }, true)
	assert(inFlight.visible and not inFlight.enabled and inFlight.label == "Saving…")

	local saved =
		SaveUiRules.quickSaveState({ isOwner = true, dirty = false, lastSaveOk = true, lastSaveAt = 123 }, false)
	assert(saved.visible and saved.enabled and saved.label == "Saved ✓" and saved.tone == "default")
	assert(saved.statusText == "Host · Saved")

	local errState = SaveUiRules.quickSaveState({ isOwner = true, lastSaveOk = false, dirty = true }, false)
	assert(errState.visible and errState.enabled and errState.label == "Retry" and errState.tone == "danger")
	assert(errState.statusText == "Host · Save error")
end

-- 4) Manual save guard branches
do
	local okGuest, msgGuest = SaveUiRules.canManualSave(false, false, 100, 0, 5)
	assert(not okGuest and msgGuest == "Only the city host can save this city.")

	local okFlight, msgFlight = SaveUiRules.canManualSave(true, true, 100, 0, 5)
	assert(not okFlight and msgFlight == "Already saving your city…")

	local okCooldown, msgCooldown = SaveUiRules.canManualSave(true, false, 103, 100, 5)
	assert(not okCooldown and msgCooldown == "Your city was just saved!")

	local okAfter, msgAfter = SaveUiRules.canManualSave(true, false, 105, 100, 5)
	assert(okAfter and msgAfter == nil)

	local okFirst, msgFirst = SaveUiRules.canManualSave(true, false, 10, 0, 5)
	assert(okFirst and msgFirst == nil)
end

print("SaveUiRules: quick save states, autosave cadence, and manual save guards passed.")
