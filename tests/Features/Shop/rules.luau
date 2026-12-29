--!strict
-- The purchase check and the daily deal. Pure rules.
local Purchasing = require("../../../src/server/Features/Shop/ShopService/Purchasing")
local DailyDeal = require("../../../src/shared/Features/Shop/DailyDeal")
local catalog = { Hat = { Price = 5 } }
local function full(item)
	return item.Price
end
local function halved(item)
	return item.Price // 2
end
assert(Purchasing.Check({ Cash = 5, Inventory = {} }, catalog, "Hat", full) == "Ok")
assert(Purchasing.Check({ Cash = 4, Inventory = {} }, catalog, "Hat", full) == "NotEnoughCash")
assert(
	Purchasing.Check({ Cash = 2, Inventory = {} }, catalog, "Hat", halved) == "Ok",
	"the deal price is what is checked"
)
assert(Purchasing.Check({ Cash = 9, Inventory = { Hat = true } }, catalog, "Hat", full) == "AlreadyOwned")
assert(Purchasing.Check({ Cash = 9, Inventory = {} }, catalog, "Nope", full) == "UnknownItem")
assert(Purchasing.Check({ Cash = 9, Inventory = {} }, catalog, 42, full) == "UnknownItem")
assert(Purchasing.Check({ Cash = 9, Inventory = {} }, catalog, "__index", full) == "UnknownItem")

-- Daily deal: one item per day, rotating in Order, discounted, never free
local dealItems = { { Id = "B", Order = 2, Price = 10 }, { Id = "A", Order = 1, Price = 3 } }
assert(
	DailyDeal.ItemId(0, dealItems) == "A"
		and DailyDeal.ItemId(1, dealItems) == "B"
		and DailyDeal.ItemId(2, dealItems) == "A"
)
assert(DailyDeal.ItemId(5, {}) == nil)
assert(
	DailyDeal.Price(dealItems[1], 1, dealItems, 0.3) == 7
		and DailyDeal.Price(dealItems[1], 0, dealItems, 0.3) == 10
)
assert(DailyDeal.Price({ Id = "A", Price = 1 }, 0, dealItems, 0.9) == 1)
assert(DailyDeal.SecondsLeft(86400 * 5) == 86400 and DailyDeal.SecondsLeft(86400 * 5 + 86399) == 1)

print("PASS shop rules")
return true
