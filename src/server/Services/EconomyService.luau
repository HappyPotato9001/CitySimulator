--!strict
--[[
	Server-authoritative city funds, tax rates, and budget application.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local EmergencyBondRules = require(ReplicatedStorage.Shared.EmergencyBondRules)
local Log = require(ReplicatedStorage.Shared.Log)
local Types = require(ReplicatedStorage.Shared.Types)

local EconomyService = {}

local money: number = Config.STARTING_MONEY
local population: number = 0
local jobs: number = 0
local remotes: any = nil
local ownerPlayer: Player? = nil
local initialized = false
local sandboxMode = false
local bond: EmergencyBondRules.BondState = EmergencyBondRules.normalize(0, 0)

local taxRates: Types.TaxRates = {
	residential = Config.DEFAULT_TAX_RESIDENTIAL,
	commercial = Config.DEFAULT_TAX_COMMERCIAL,
	industrial = Config.DEFAULT_TAX_INDUSTRIAL,
}

local lastBudget: Types.BudgetBreakdown = {
	residentialTax = 0,
	commercialTax = 0,
	industrialTax = 0,
	ticketRevenue = 0,
	tourismRevenue = 0,
	exportRevenue = 0,
	totalIncome = 0,
	roadMaintenance = 0,
	buildingMaintenance = 0,
	powerMaintenance = 0,
	waterMaintenance = 0,
	sewageMaintenance = 0,
	transitMaintenance = 0,
	fireMaintenance = 0,
	policeMaintenance = 0,
	healthcareMaintenance = 0,
	educationMaintenance = 0,
	wasteMaintenance = 0,
	serviceMaintenance = 0,
	tourismMaintenance = 0,
	connectionMaintenance = 0,
	importCost = 0,
	totalExpenses = 0,
	netIncome = 0,
	netPerMinute = 0,
	tickIntervalSeconds = Config.SIM_TICK_INTERVAL,
}

local lastIndicators: Types.EconomyIndicators = {
	employmentRate = 100,
	unemployment = 0,
	businessProfitability = 50,
	consumerDemand = 50,
	purchasingPower = 50,
	costOfLiving = 40,
	cityAttractiveness = 40,
	economicGrowth = 0,
	workforceNote = "Workforce idle",
}
local prevNet = 0

local function sanitizeMoney(n: number): number
	if n ~= n or n == math.huge or n == -math.huge then
		warn("[EconomyService] Invalid money value sanitized")
		return 0
	end
	return math.floor(n)
end

local function clampTax(n: number): number
	if typeof(n) ~= "number" or n ~= n then
		return Config.DEFAULT_TAX_RESIDENTIAL
	end
	return math.clamp(math.floor(n + 0.5), Config.TAX_RATE_MIN, Config.TAX_RATE_MAX)
end

local function broadcastEconomy()
	if not remotes then
		return
	end
	local snapshot: Types.EconomySnapshot = {
		money = money,
		population = population,
		jobs = jobs,
		incomePerTick = lastBudget.totalIncome,
		expensesPerTick = lastBudget.totalExpenses,
		happiness = 0,
	}
	remotes.EconomyUpdated:FireAllClients(snapshot)
end

function EconomyService.init(remoteMap: any)
	remotes = remoteMap
	if initialized then
		return
	end
	initialized = true
	money = Config.STARTING_MONEY
	population = 0
	jobs = 0
	taxRates = {
		residential = Config.DEFAULT_TAX_RESIDENTIAL,
		commercial = Config.DEFAULT_TAX_COMMERCIAL,
		industrial = Config.DEFAULT_TAX_INDUSTRIAL,
	}
	lastBudget = {
		residentialTax = 0,
		commercialTax = 0,
		industrialTax = 0,
		ticketRevenue = 0,
		tourismRevenue = 0,
		exportRevenue = 0,
		totalIncome = 0,
		roadMaintenance = 0,
		buildingMaintenance = 0,
		powerMaintenance = 0,
		waterMaintenance = 0,
		sewageMaintenance = 0,
		transitMaintenance = 0,
		fireMaintenance = 0,
		policeMaintenance = 0,
		healthcareMaintenance = 0,
		educationMaintenance = 0,
		wasteMaintenance = 0,
		serviceMaintenance = 0,
		tourismMaintenance = 0,
		connectionMaintenance = 0,
		importCost = 0,
		totalExpenses = 0,
		netIncome = 0,
		netPerMinute = 0,
		tickIntervalSeconds = Config.SIM_TICK_INTERVAL,
	}
	prevNet = 0

	Players.PlayerAdded:Connect(function(player)
		if ownerPlayer == nil then
			ownerPlayer = player
			Log.debug("[EconomyService] City owner:", player.Name)
		end
		task.defer(function()
			broadcastEconomy()
		end)
	end)

	Players.PlayerRemoving:Connect(function(player)
		if ownerPlayer == player then
			ownerPlayer = nil
			local remaining = Players:GetPlayers()
			if #remaining > 0 then
				ownerPlayer = remaining[1]
			end
		end
	end)

	-- SaveDataService may assign the host before this service connects
	-- PlayerAdded (for players already present during server startup).
	local existingPlayers = Players:GetPlayers()
	if ownerPlayer == nil and #existingPlayers > 0 then
		ownerPlayer = existingPlayers[1]
	end

	Log.debug(string.format("[EconomyService] Starting money: $%d", money))
end

function EconomyService.getMoney(): number
	return money
end

--- Restore / grant path — does not fire construction events.
function EconomyService.setMoney(amount: number, reason: string?)
	money = sanitizeMoney(math.clamp(amount, 0, 1_000_000_000))
	if reason then
		Log.debug(string.format("[EconomyService] setMoney $%d (%s)", money, reason))
	end
	broadcastEconomy()
end

function EconomyService.addMoney(amount: number, reason: string?)
	if typeof(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return
	end
	money = sanitizeMoney(money + math.floor(amount))
	if reason then
		Log.debug(string.format("[EconomyService] +$%d (%s) → $%d", math.floor(amount), reason, money))
	end
	broadcastEconomy()
end

function EconomyService.getOwnerPlayer(): Player?
	return ownerPlayer
end

function EconomyService.setOwnerPlayer(player: Player?)
	ownerPlayer = player
end

function EconomyService.getPopulation(): number
	return population
end

function EconomyService.getJobs(): number
	return jobs
end

function EconomyService.getTaxRates(): Types.TaxRates
	return {
		residential = taxRates.residential,
		commercial = taxRates.commercial,
		industrial = taxRates.industrial,
	}
end

function EconomyService.getLastBudget(): Types.BudgetBreakdown
	local budget = table.clone(lastBudget)
	budget.bondRemaining = bond.remaining
	budget.bondsTaken = bond.taken
	return budget
end

function EconomyService.setPopulation(value: number)
	population = math.max(0, math.floor(value))
end

function EconomyService.setJobs(value: number)
	jobs = math.max(0, math.floor(value))
end

function EconomyService.setTaxRates(res: number, com: number, ind: number): (boolean, string?, Types.TaxRates)
	taxRates = {
		residential = clampTax(res),
		commercial = clampTax(com),
		industrial = clampTax(ind),
	}
	return true, "Tax rates updated", EconomyService.getTaxRates()
end

function EconomyService.isSandboxMode(): boolean
	return sandboxMode
end

function EconomyService.setSandboxMode(enabled: boolean)
	sandboxMode = enabled == true
	Log.debug("[EconomyService] sandboxMode =", sandboxMode)
	broadcastEconomy()
end

function EconomyService.trySpend(amount: number, reason: string?): boolean
	amount = sanitizeMoney(amount)
	if amount < 0 then
		warn("[EconomyService] Rejected negative spend:", reason)
		return false
	end
	if amount == 0 or sandboxMode then
		return true
	end
	if money < amount then
		return false
	end
	money = sanitizeMoney(money - amount)
	Log.debug(string.format("[EconomyService] Spent $%d (%s). Balance: $%d", amount, reason or "?", money))
	broadcastEconomy()
	return true
end

function EconomyService.refund(amount: number, reason: string?)
	amount = sanitizeMoney(math.max(0, amount))
	if amount == 0 then
		return
	end
	money = sanitizeMoney(money + amount)
	Log.debug(string.format("[EconomyService] Refunded $%d (%s). Balance: $%d", amount, reason or "?", money))
	broadcastEconomy()
end

function EconomyService.canAfford(amount: number): boolean
	if sandboxMode then
		return true
	end
	return money >= sanitizeMoney(amount)
end

--- Restore path (save load / new city). Values are sanitized here.
function EconomyService.setBondState(remaining: any, taken: any)
	bond = EmergencyBondRules.normalize(remaining, taken)
end

function EconomyService.getBondState(): EmergencyBondRules.BondState
	return { remaining = bond.remaining, taken = bond.taken }
end

--- Server-only. Caller must already have checked ownership and world readiness.
function EconomyService.issueEmergencyBond(): (boolean, string)
	local ok, message = EmergencyBondRules.canIssue(bond, money, lastBudget.totalIncome)
	if not ok then
		return false, message
	end
	bond = EmergencyBondRules.issue(bond)
	money = sanitizeMoney(money + EmergencyBondRules.PRINCIPAL)
	lastBudget.bondRemaining = bond.remaining
	Log.debug(string.format("[EconomyService] Emergency bond issued. Balance: $%d, owed $%d", money, bond.remaining))
	broadcastEconomy()
	return true,
		string.format(
			"Emergency bond: +$%d. $%d will be repaid from %d%% of tax income.",
			EmergencyBondRules.PRINCIPAL,
			bond.remaining,
			math.floor(EmergencyBondRules.REPAY_SHARE * 100)
		)
end

function EconomyService.applySimulationTick(
	agg: Types.CityAggregates,
	roadCount: number,
	levelMaintenanceTotal: number,
	utilityMaint: { power: number, water: number, sewage: number }?,
	residentialActivityFactor: number?,
	transitMaint: number?,
	ticketRevenue: number?,
	serviceMaintByCategory: { [string]: number }?,
	phase9: {
		tourismRevenue: number?,
		exportRevenue: number?,
		importCost: number?,
		tourismMaintenance: number?,
		connectionMaintenance: number?,
		comTaxMult: number?,
		shortageSeverity: number?,
		attractiveness: number?,
		railTicketRevenue: number?,
		driverBonusRevenue: number?,
	}?
): Types.BudgetBreakdown
	local rates = taxRates
	local resFactor = math.clamp(residentialActivityFactor or 1, 0, 1)
	local p9 = phase9 or {}

	local function fin(n: number): number
		if n ~= n or n == math.huge or n == -math.huge or n < 0 then
			return 0
		end
		return n
	end

	-- District tax adjustments applied as weighted average on building stock
	local DistrictService = require(script.Parent.DistrictService)
	local BuildingService = require(script.Parent.BuildingService)
	local resAdjSum, resAdjN = 0, 0
	local comAdjSum, comAdjN = 0, 0
	local indAdjSum, indAdjN = 0, 0
	for _, b in BuildingService.getBuildings() do
		if not b.operational or b.occupied <= 0 then
			continue
		end
		local adj = DistrictService.getTaxAdj(b.x, b.z, b.zoneType)
		if b.zoneType == "Residential" then
			resAdjSum += adj * b.occupied
			resAdjN += b.occupied
		elseif b.zoneType == "Commercial" then
			comAdjSum += adj * b.occupied
			comAdjN += b.occupied
		else
			indAdjSum += adj * b.occupied
			indAdjN += b.occupied
		end
	end
	local resRate = math.clamp(rates.residential + (if resAdjN > 0 then resAdjSum / resAdjN else 0), 0, 20)
	local comRate = math.clamp(rates.commercial + (if comAdjN > 0 then comAdjSum / comAdjN else 0), 0, 20)
	local indRate = math.clamp(rates.industrial + (if indAdjN > 0 then indAdjSum / indAdjN else 0), 0, 20)

	local shortage = math.clamp(p9.shortageSeverity or 0, 0, 1)
	local comMult = math.max(0.4, (p9.comTaxMult or 1) * (1 - shortage * 0.35))

	local resTax = fin(agg.residentialOccupied * Config.TAX_PER_RESIDENT * (resRate / 10) * resFactor)
	local comTax = fin(agg.commercialJobsFilled * Config.TAX_PER_COMMERCIAL_JOB * (comRate / 10) * comMult)
	local indTax = fin(agg.industrialJobsFilled * Config.TAX_PER_INDUSTRIAL_JOB * (indRate / 10))
	local tickets = fin(ticketRevenue or 0)
	local railTickets = fin(p9.railTicketRevenue or 0)
	local driverBonusRev = fin(p9.driverBonusRevenue or 0)
	local tourism = fin(p9.tourismRevenue or 0)
	local exports = fin(p9.exportRevenue or 0)

	local income = resTax + comTax + indTax + tickets + tourism + exports
	local displayTotalIncome = income + railTickets + driverBonusRev
	local RoadService = require(script.Parent.RoadService)
	local TrafficControlService = require(script.Parent.TrafficControlService)
	local roadMaint = fin(RoadService.getMaintenanceTotal() + TrafficControlService.getMaintenanceTotal())
	if roadMaint <= 0 and roadCount > 0 then
		roadMaint = fin(roadCount * Config.ROAD_MAINTENANCE_PER_CELL)
	end
	local bldgMaint = fin(levelMaintenanceTotal)
	local powerMaint = fin(if utilityMaint then utilityMaint.power else 0)
	local waterMaint = fin(if utilityMaint then utilityMaint.water else 0)
	local sewageMaint = fin(if utilityMaint then utilityMaint.sewage else 0)
	local energyShare = DistrictService.getEnergyConservationShare(BuildingService.getBuildings())
	powerMaint *= (1 - energyShare * 0.12)

	local transitCost = fin(transitMaint or 0)
	local cats = serviceMaintByCategory or {}
	local fireM = fin(cats.Fire or 0)
	local policeM = fin(cats.Police or 0)
	local healthM = fin(cats.Healthcare or 0)
	local eduM = fin(cats.Education or 0)
	local wasteM = fin(cats.Waste or 0)
	local serviceTotal = fireM + policeM + healthM + eduM + wasteM
	local tourMaint = fin(p9.tourismMaintenance or 0)
	local connMaint = fin(p9.connectionMaintenance or 0)
	local imports = fin(p9.importCost or 0)

	local expenses = roadMaint
		+ bldgMaint
		+ powerMaint
		+ waterMaint
		+ sewageMaint
		+ transitCost
		+ serviceTotal
		+ tourMaint
		+ connMaint
		+ imports
	local net = income - expenses
	local displayNet = displayTotalIncome - expenses

	money = sanitizeMoney(money + net)
	local bondPayment = EmergencyBondRules.repayment(bond.remaining, income, money)
	if bondPayment > 0 then
		money = sanitizeMoney(money - bondPayment)
		bond = { remaining = bond.remaining - bondPayment, taken = bond.taken }
	end
	local perMinute = displayNet * (60 / math.max(Config.SIM_TICK_INTERVAL, 0.001))

	-- Indicators (smoothed)
	local workers = math.max(agg.availableWorkers or agg.population * 0.6, 1)
	local filled = agg.totalJobsFilled or 0
	local unemp = math.clamp(agg.unemployment or 0, 0, 100)
	local empRate = math.clamp(100 - unemp, 0, 100)
	local profit = math.clamp(55 + (comTax + indTax) * 0.08 - shortage * 25 - (rates.commercial - 10) * 2, 0, 100)
	local purchase = math.clamp(70 - unemp * 0.45 - (rates.residential - 10) * 2.5, 15, 100)
	local col = math.clamp(30 + rates.residential * 1.5 + rates.commercial * 0.8, 10, 100)
	local attract = math.clamp((p9.attractiveness or 0) * 0.6 + (agg.avgLandValue or 40) * 0.4, 0, 100)
	local growthRaw = math.clamp((net - prevNet) * 0.15 + (empRate - 50) * 0.1, -50, 50)
	prevNet = net
	local s = 0.35
	lastIndicators = {
		employmentRate = math.floor(lastIndicators.employmentRate * (1 - s) + empRate * s + 0.5),
		unemployment = math.floor(unemp + 0.5),
		businessProfitability = math.floor(lastIndicators.businessProfitability * (1 - s) + profit * s + 0.5),
		consumerDemand = math.floor(math.clamp(purchase * 0.7 + filled * 0.02, 0, 100) + 0.5),
		purchasingPower = math.floor(lastIndicators.purchasingPower * (1 - s) + purchase * s + 0.5),
		costOfLiving = math.floor(col + 0.5),
		cityAttractiveness = math.floor(lastIndicators.cityAttractiveness * (1 - s) + attract * s + 0.5),
		economicGrowth = math.floor(lastIndicators.economicGrowth * (1 - s) + growthRaw * s + 0.5),
		workforceNote = string.format(
			"%d workers · %d jobs filled · %.0f%% unemployed%s",
			math.floor(workers),
			math.floor(filled),
			unemp,
			if shortage > 0.2 then " · goods shortage" else ""
		),
	}

	lastBudget = {
		residentialTax = math.floor(resTax * 100) / 100,
		commercialTax = math.floor(comTax * 100) / 100,
		industrialTax = math.floor(indTax * 100) / 100,
		ticketRevenue = math.floor((tickets + railTickets + driverBonusRev) * 100) / 100,
		railTicketRevenue = math.floor(railTickets * 100) / 100,
		driverBonusRevenue = math.floor(driverBonusRev * 100) / 100,
		tourismRevenue = math.floor(tourism * 100) / 100,
		exportRevenue = math.floor(exports * 100) / 100,
		totalIncome = math.floor(displayTotalIncome * 100) / 100,
		roadMaintenance = math.floor(roadMaint * 100) / 100,
		buildingMaintenance = math.floor(bldgMaint * 100) / 100,
		powerMaintenance = math.floor(powerMaint * 100) / 100,
		waterMaintenance = math.floor(waterMaint * 100) / 100,
		sewageMaintenance = math.floor(sewageMaint * 100) / 100,
		transitMaintenance = math.floor(transitCost * 100) / 100,
		fireMaintenance = math.floor(fireM * 100) / 100,
		policeMaintenance = math.floor(policeM * 100) / 100,
		healthcareMaintenance = math.floor(healthM * 100) / 100,
		educationMaintenance = math.floor(eduM * 100) / 100,
		wasteMaintenance = math.floor(wasteM * 100) / 100,
		serviceMaintenance = math.floor(serviceTotal * 100) / 100,
		tourismMaintenance = math.floor(tourMaint * 100) / 100,
		connectionMaintenance = math.floor(connMaint * 100) / 100,
		importCost = math.floor(imports * 100) / 100,
		totalExpenses = math.floor(expenses * 100) / 100,
		netIncome = math.floor(displayNet * 100) / 100,
		netPerMinute = math.floor(perMinute * 100) / 100,
		tickIntervalSeconds = Config.SIM_TICK_INTERVAL,
		bondRepayment = bondPayment,
		bondRemaining = bond.remaining,
	}

	Log.debug(
		string.format(
			"[EconomyService] Tick net=%+.2f tour=%.0f trade=%+.0f money=$%d",
			lastBudget.netIncome,
			tourism,
			exports - imports,
			money
		)
	)

	return EconomyService.getLastBudget()
end

function EconomyService.getIndicators(): Types.EconomyIndicators
	return table.clone(lastIndicators)
end

function EconomyService.getSnapshot(): Types.EconomySnapshot
	return {
		money = money,
		population = population,
		jobs = jobs,
		incomePerTick = lastBudget.totalIncome,
		expensesPerTick = lastBudget.totalExpenses,
		happiness = 0,
	}
end

function EconomyService.notify(player: Player?, message: string, kind: string?)
	if not remotes then
		return
	end
	if player then
		remotes.Notify:FireClient(player, message, kind or "info")
	else
		remotes.Notify:FireAllClients(message, kind or "info")
	end
end

function EconomyService.broadcastMoney()
	broadcastEconomy()
end

function EconomyService.getFinancialHealthSummary(): {
	rating: string,
	netIncome: number,
	railShare01: number,
	sandboxMode: boolean,
}
	local net = lastBudget.netIncome
	local income = math.max(1, lastBudget.totalIncome)
	local railRev = (lastBudget.railTicketRevenue or 0) + (lastBudget.driverBonusRevenue or 0)
	local rating = if sandboxMode
		then "Sandbox"
		elseif net >= 400 then "Thriving"
		elseif net >= 0 then "Balanced"
		elseif money >= 2500 then "Deficit"
		else "Critical"
	return {
		rating = rating,
		netIncome = net,
		railShare01 = math.clamp(railRev / income, 0, 1),
		sandboxMode = sandboxMode,
	}
end

return EconomyService
