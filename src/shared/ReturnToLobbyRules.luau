--!strict
local ReturnToLobbyRules = {}

ReturnToLobbyRules.TRANSFER_TIMEOUT = 45

function ReturnToLobbyRules.matchesAttempt(transferData: any, attemptId: number): boolean
	return typeof(transferData) == "table" and transferData.cityLobbyReturnAttempt == attemptId
end

function ReturnToLobbyRules.transferFailureMessage(saved: boolean): string
	return if saved
		then "City saved. The lobby transfer did not finish. Try again."
		else "The lobby transfer did not finish. Try again."
end

export type Context = {
	enabled: boolean,
	isStudio: boolean,
	isOwner: boolean,
	isReady: boolean,
	isLoading: boolean,
	isSaving: () -> boolean,
	waitStep: (() -> ())?,
	maxWaitSteps: number?,
	saveCity: () -> (boolean, string?),
	teleport: () -> (boolean, string?),
}

export type Result = {
	ok: boolean,
	saved: boolean,
	message: string,
}

function ReturnToLobbyRules.execute(ctx: Context): Result
	if not ctx.enabled then
		return {
			ok = false,
			saved = false,
			message = "Public lobby is currently disabled.",
		}
	end

	if ctx.isLoading then
		return {
			ok = false,
			saved = false,
			message = "Please wait for your city to finish loading before returning to the lobby.",
		}
	end

	local needsSave = ctx.isOwner and ctx.isReady
	if needsSave then
		if ctx.isSaving() and ctx.waitStep then
			local maxSteps = ctx.maxWaitSteps or 30
			local step = 0
			while ctx.isSaving() and step < maxSteps do
				step += 1
				ctx.waitStep()
			end
		end
		if ctx.isSaving() then
			return {
				ok = false,
				saved = false,
				message = "A save is already in progress. Please try again in a moment.",
			}
		end
		local saveOk, saveErr = ctx.saveCity()
		if not saveOk then
			return {
				ok = false,
				saved = false,
				message = if saveErr and saveErr ~= ""
					then ("Could not save your city: " .. saveErr)
					else "Could not save your city before returning to the lobby. Please try again.",
			}
		end
	end

	if ctx.isStudio then
		return {
			ok = false,
			saved = needsSave,
			message = if needsSave
				then "City saved! Returning to the public lobby is available in the published experience."
				else "Returning to the public lobby is available in the published experience.",
		}
	end

	local tpOk = ctx.teleport()
	if not tpOk then
		return {
			ok = false,
			saved = needsSave,
			message = ReturnToLobbyRules.transferFailureMessage(needsSave),
		}
	end

	return {
		ok = true,
		saved = needsSave,
		message = if needsSave
			then "City saved! Returning to Grand Plaza lobby…"
			else "Returning to Grand Plaza lobby…",
	}
end

return table.freeze(ReturnToLobbyRules)
