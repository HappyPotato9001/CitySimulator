local rules = require("../src/shared/ServiceUpgradeRules")
for _, kind in
	{
		"Clinic",
		"Hospital",
		"WaterTower",
		"WaterPump",
		"SmallPowerPlant",
		"Substation",
		"LargePowerPlant",
		"SewagePlant",
		"SewageOutlet",
	}
do
	local defs = rules.getForKind(kind)
	assert(#defs == 2)
	local id = defs[1].id
	assert(not rules.plan(kind, nil, nil, "unknown", true))
	assert(not rules.plan(kind, nil, nil, id, false))
	local bought = assert(rules.plan(kind, nil, nil, id, true))
	assert(bought.cost == defs[1].cost and bought.cost > 0)
	assert(not rules.plan(kind, bought.upgrades, nil, id, true))
	local paused = assert(rules.plan(kind, bought.upgrades, nil, id, false))
	local off = rules.computeBonuses(kind, paused.upgrades, paused.disabledUpgrades)
	assert(paused.cost == 0 and off.capacityBonus == 0 and off.maintenanceBonus == 0)
	local resumed = assert(rules.plan(kind, paused.upgrades, paused.disabledUpgrades, id, true))
	local on = rules.computeBonuses(kind, resumed.upgrades, resumed.disabledUpgrades)
	assert(resumed.cost == 0 and on.capacityBonus == defs[1].capacityDelta and on.maintenanceBonus > 0)
	local both = assert(rules.plan(kind, resumed.upgrades, nil, defs[2].id, true))
	assert(#both.upgrades == 2 and #bought.upgrades == 1 and both.cost == defs[2].cost)
end
for _, kind in
	{
		"FireStation",
		"PoliceStation",
		"Clinic",
		"Hospital",
		"ElementarySchool",
		"HighSchool",
		"University",
		"WasteDepot",
		"RecyclingCenter",
		"WastePlant",
		"SmallPowerPlant",
		"LargePowerPlant",
		"Substation",
		"WaterTower",
		"WaterPump",
		"SewageOutlet",
		"SewagePlant",
	}
do
	local defs = rules.getForKind(kind)
	assert(#defs == 2, "Expected 2 upgrades for " .. kind)
	for _, def in defs do
		assert(table.isfrozen(def), "Expected frozen CivicUpgradeDef for " .. def.id)
		local expected = string.format("+$%d", def.maintenanceDelta)
		assert(
			string.find(def.description, expected, 1, true) ~= nil,
			string.format("%s/%s description missing upkeep %s: %s", kind, def.id, expected, def.description)
		)
	end
end
print("ServiceUpgradeRules: purchase, pause, resume, upkeep descriptions, invalid ids and both slots passed")
