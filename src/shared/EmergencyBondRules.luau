--!strict
--[[
	Pure rules for the one-time emergency municipal bond (Option A in
	ECONOMY_RECOVERY_PROPOSAL.md). No Roblox APIs so Lune can test it.

	A broke city with no income may take one $5,000 bond per city slot.
	It is repaid ($5,500 total, 10% fee) from 15% of each tick's gross income,
	never pushing the treasury below $0.
]]

local EmergencyBondRules = {}

EmergencyBondRules.PRINCIPAL = 5_000
EmergencyBondRules.FEE_RATE = 0.10
EmergencyBondRules.TOTAL_OWED = 5_500 -- PRINCIPAL * (1 + FEE_RATE)
EmergencyBondRules.REPAY_SHARE = 0.15
EmergencyBondRules.MAX_PER_CITY = 1
-- Below one road cell + one zone cell ($100 + $50) the city cannot start earning.
EmergencyBondRules.BROKE_BELOW = 150
EmergencyBondRules.MAX_TRACKED = 1_000_000

export type BondState = {
	remaining: number,
	taken: number,
}

local function finiteInt(value: any, minValue: number, maxValue: number): number
	if typeof(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return minValue
	end
	return math.clamp(math.floor(value), minValue, maxValue)
end

--- Sanitizes saved/untrusted bond fields. Missing fields mean "no bond".
function EmergencyBondRules.normalize(remaining: any, taken: any): BondState
	return {
		remaining = finiteInt(remaining, 0, EmergencyBondRules.MAX_TRACKED),
		taken = finiteInt(taken, 0, 1_000),
	}
end

--- Returns (ok, message). Pure eligibility check; the server supplies every value.
function EmergencyBondRules.canIssue(state: BondState, money: number, lastTickIncome: number): (boolean, string)
	if state.taken >= EmergencyBondRules.MAX_PER_CITY then
		return false, "This city has already used its one emergency bond."
	end
	if state.remaining > 0 then
		return false, "Repay the current bond first."
	end
	if typeof(money) ~= "number" or money ~= money or money >= EmergencyBondRules.BROKE_BELOW then
		return false,
			string.format("Emergency bonds are only for cities with under $%d.", EmergencyBondRules.BROKE_BELOW)
	end
	if typeof(lastTickIncome) ~= "number" or lastTickIncome ~= lastTickIncome or lastTickIncome > 0 then
		return false, "Your city still earns tax income — wait for it to recover."
	end
	return true, "Emergency bond approved"
end

--- Returns the state after issuing. Call only after canIssue succeeded.
function EmergencyBondRules.issue(state: BondState): BondState
	return {
		remaining = EmergencyBondRules.TOTAL_OWED,
		taken = state.taken + 1,
	}
end

--- Repayment for one tick: 15% of gross income, capped by the debt and the
--- money available after the tick's net (so repayment never makes money < 0).
function EmergencyBondRules.repayment(remaining: number, grossIncome: number, moneyAfterNet: number): number
	if remaining <= 0 or grossIncome ~= grossIncome or grossIncome <= 0 or moneyAfterNet <= 0 then
		return 0
	end
	local share = math.floor(grossIncome * EmergencyBondRules.REPAY_SHARE)
	return math.max(0, math.min(remaining, share, math.floor(moneyAfterNet)))
end

return EmergencyBondRules
