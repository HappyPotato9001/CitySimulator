-- Pure checks for the one-time emergency bond (Option A). No Roblox services.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Rules = luau.load(fs.readFile("src/shared/EmergencyBondRules.luau"), { debugName = "EmergencyBondRules" })()

local checks = 0
local function check(label: string, condition: boolean)
	assert(condition, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

local fresh = Rules.normalize(nil, nil)
check("missing fields mean no bond", fresh.remaining == 0 and fresh.taken == 0)
check(
	"NaN/inf/negative sanitized",
	(function()
		local s = Rules.normalize(0 / 0, -5)
		local t = Rules.normalize(math.huge, 2.7)
		return s.remaining == 0 and s.taken == 0 and t.remaining == 0 and t.taken == 2
	end)()
)
check("total owed is principal + 10%", Rules.TOTAL_OWED == math.floor(Rules.PRINCIPAL * (1 + Rules.FEE_RATE) + 0.5))

check("eligible when broke with no income", (Rules.canIssue(fresh, 0, 0)))
check("eligible at $149", (Rules.canIssue(fresh, 149, -10)))
check("refused at $150", not Rules.canIssue(fresh, 150, 0))
check("refused with positive income", not Rules.canIssue(fresh, 0, 0.01))
check("refused on NaN money", not Rules.canIssue(fresh, 0 / 0, 0))
check("refused on NaN income", not Rules.canIssue(fresh, 0, 0 / 0))

local issued = Rules.issue(fresh)
check("issue sets debt and count", issued.remaining == Rules.TOTAL_OWED and issued.taken == 1)
check("second bond refused (lifetime cap)", not Rules.canIssue(issued, 0, 0))
check("refused after repaid (cap still 1)", not Rules.canIssue({ remaining = 0, taken = 1 }, 0, 0))
check("refused while debt outstanding", not Rules.canIssue({ remaining = 10, taken = 0 }, 0, 0))

check("repay 15% of income", Rules.repayment(5500, 1000, 10_000) == 150)
check("repay capped by debt", Rules.repayment(20, 1000, 10_000) == 20)
check("repay never makes money negative", Rules.repayment(5500, 1000, 40) == 40)
check("no repay when money <= 0", Rules.repayment(5500, 1000, 0) == 0)
check("no repay without income", Rules.repayment(5500, 0, 10_000) == 0)
check("no repay when debt cleared", Rules.repayment(0, 1000, 10_000) == 0)
check("no repay on NaN income", Rules.repayment(5500, 0 / 0, 10_000) == 0)

-- Full repayment loop: never overpays, totals exactly TOTAL_OWED.
local state = Rules.issue(fresh)
local paid, ticks = 0, 0
while state.remaining > 0 and ticks < 10_000 do
	local p = Rules.repayment(state.remaining, 333, 1_000_000)
	paid += p
	state = { remaining = state.remaining - p, taken = state.taken }
	ticks += 1
end
check("repayment converges to exactly total owed", paid == Rules.TOTAL_OWED and state.remaining == 0)

print(string.format("EmergencyBondRules: %d checks passed", checks))
