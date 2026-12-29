--!strict
-- The coin shop's server side loaded for real through the harness: validated, rate-limited, reported purchases.
local H = require("../../lib/harness")
local Purchasing = require("../../../src/server/Features/Shop/ShopService/Purchasing")
local DailyDeal = require("../../../src/shared/Features/Shop/DailyDeal")
local RateLimit = require("../../../src/shared/Utils/RateLimit")
local ShopCatalog = require("../../../src/shared/Features/Inventory/Catalog")

local DAY = 86400

local function shop(cash: number?)
	local data = { Cash = cash or 0, Inventory = {} }
	local dataService = H.dataService(data)
	local telemetry = H.spy()
	local packets = { BuyItem = {}, ShopOpened = { OnServerEvent = H.signal() } }
	local clock = H.clock(DAY * 200 + 60)
	local service = H.load("src/server/Features/Shop/ShopService/init.luau", {
		ReplicatedStorage = {
			Features = {
				Inventory = { Catalog = ShopCatalog },
				Shop = { Config = { DealDiscount = 0.3 }, DailyDeal = DailyDeal, Packets = packets },
			},
			Utils = { Day = require("../../../src/shared/Utils/Day"), RateLimit = RateLimit },
		},
	}, { os = clock.os, script = { Purchasing = Purchasing } })
	service:Init({
		DataService = dataService,
		TelemetryService = telemetry,
		AchievementService = H.spy(),
		ComplianceService = H.spy(),
	})
	service:Start()
	return service, data, telemetry, packets, dataService
end

local function calls(spy: any, method: string): { { any } }
	local found = {}
	for _, call in spy.Calls do
		if call.Method == method then
			table.insert(found, call.Args)
		end
	end
	return found
end

-- Coin purchase: validated, charged at the server's deal price once, reported as a Purchase.
do
	local service, data, telemetry, packets, dataService = shop(0)
	local player = H.player()
	assert(packets.BuyItem.OnServerInvoke, "coin purchases are served")
	packets.ShopOpened.OnServerEvent:Fire(player)
	local opened = calls(telemetry, "Funnel")
	assert(
		#opened == 1 and opened[1][2] == "Shop" and opened[1][4] == "Opened",
		"opening the shop starts a shop funnel session"
	)
	assert(calls(telemetry, "Onboarding")[1][2] == "OpenedShop", "and reports the onboarding step")
	local ok, reason = service:Buy(player, "RedHat", 1e6)
	assert(not ok and reason == "NotEnoughCash" and data.Cash == 0)
	assert(select(2, service:Buy(player, "Nope")) == "UnknownItem")
	assert(select(2, service:Buy(player, 7)) == "UnknownItem", "a non-string id is refused")
	data.Cash = 100
	local item = ShopCatalog.ById.GoldenCrown
	local price = DailyDeal.Price(item, 200, ShopCatalog.Items, 0.3)
	for _, shown in { price - 1, 0 / 0, "9999", false } do
		assert(select(2, service:Buy(player, "GoldenCrown", shown)) == "PriceChanged" and data.Cash == 100)
		dataService.PlayerReleasing:Fire(player) -- fresh request budget
	end
	assert(
		service:Buy(player, "GoldenCrown", price + 1),
		"a price that dropped is charged at the lower price"
	)
	assert(data.Cash == 100 - price and data.Inventory.GoldenCrown == true)
	assert(
		select(2, service:Buy(player, "GoldenCrown", price)) == "AlreadyOwned" and data.Cash == 100 - price
	)
	local purchases = calls(telemetry, "Purchase")
	assert(#purchases == 1, "one report per purchase, none for a refusal")
	assert(purchases[1][2] == "Item" and purchases[1][3] == "GoldenCrown" and purchases[1][4] == price)
end

-- Rate limit: a burst of shop requests from one player is cut off on the server, other players are not.
do
	local service, data, _, _, dataService = shop(1000)
	local spammer, other = H.player(1), H.player(2)
	local refused = 0
	for _ = 1, 20 do
		local _, reason = service:Buy(spammer, "Nope")
		if reason == "TooFast" then
			refused += 1
		end
	end
	assert(refused >= 10, `only {refused} of 20 burst requests were refused`)
	assert(
		select(2, service:Buy(spammer, "RedHat", 1e6)) == "TooFast",
		"every shop request shares the budget"
	)
	assert(data.Inventory.RedHat == nil)
	assert(select(2, service:Buy(other, "Nope")) == "UnknownItem", "the limit is per player")
	dataService.PlayerReleasing:Fire(spammer)
	assert(select(2, service:Buy(spammer, "Nope")) == "UnknownItem", "a leaving player's budget is dropped")
	service:Destroy()
end

print("PASS shop: coin purchases validated, charged at the server's price once, reported and rate-limited")
return true
