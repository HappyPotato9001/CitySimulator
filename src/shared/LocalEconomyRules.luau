--!strict
local LocalEconomyRules = {}

LocalEconomyRules.SHOP_CAPACITY = 12
LocalEconomyRules.PRODUCER_CAPACITY = 32
LocalEconomyRules.REORDER_AT = 4
LocalEconomyRules.DELIVERY_OPEN_HOUR = 6
LocalEconomyRules.DELIVERY_CLOSE_HOUR = 20

return table.freeze(LocalEconomyRules)
