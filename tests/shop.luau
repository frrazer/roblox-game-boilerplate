--!strict
-- The shop's server side loaded for real through the harness: offer validation (Offers, pure), ShopService
-- coin purchases and Robux prompts (validated, rate-limited, reported), GamePassService ownership and
-- TelemetryService:Purchase shaping. No real prompt or purchase happens: MarketplaceService is a stub.
local H = require("./lib/harness")
local Purchasing = require("../src/server/Services/ShopService/Purchasing")
local DailyDeal = require("../src/shared/Utils/DailyDeal")
local RateLimit = require("../src/shared/Utils/RateLimit")
local ShopCatalog = require("../src/shared/Config/ShopCatalog")

local DAY = 86400
local scripts: { [string]: any } = { Purchasing = Purchasing }
local config: { [string]: any } = { GameConfig = { ShopDealDiscount = 0.3 }, ShopCatalog = ShopCatalog }

-- feature: robux
local Offers = require("../src/server/Services/ShopService/Offers")
local Monetization = require("../src/shared/Config/Monetization")

-- Test ids: the shipped config holds placeholders (0) only.
local monetization = {
	GamePasses = {
		DoubleCoins = { Id = 11, Name = "2x Coins", Description = "", Icon = "", Order = 1 },
		Vip = { Id = 0, Name = "VIP", Description = "", Icon = "", Order = 2 },
	},
	CoinPacks = {
		Coins100 = { Id = 21, Coins = 100, Order = 1, Icon = "" },
		Coins550 = { Id = 0, Coins = 550, Order = 2, Icon = "" },
	},
}

-- Offers: the pure check behind every prompt request.
do
	local function none(_name: string): boolean
		return false
	end
	local function all(_name: string): boolean
		return true
	end
	assert(select(1, Offers.Check(monetization, "Product", "Coins100", none)) == "Ok")
	assert(select(2, Offers.Check(monetization, "Product", "Coins100", none)) == 21)
	assert(select(2, Offers.Check(monetization, "Pass", "DoubleCoins", none)) == 11)
	assert(Offers.Check(monetization, "Pass", "DoubleCoins", all) == "AlreadyOwned")
	assert(Offers.Check(monetization, "Product", "Coins100", all) == "Ok", "a product can be bought again")
	assert(
		Offers.Check(monetization, "Product", "Coins550", none) == "Soon",
		"a placeholder id never prompts"
	)
	assert(Offers.Check(monetization, "Pass", "Vip", none) == "Soon")
	for _, bad in { { "Pass", "Coins100" }, { "Product", "Nope" }, { "Gift", "Coins100" }, { 1, "x" } } do
		assert(Offers.Check(monetization, bad[1], bad[2], none) == "UnknownOffer")
	end
	assert(Offers.Check(monetization, "Product", 42, none) == "UnknownOffer")
	assert(Offers.Check(monetization, "Product", "__index", none) == "UnknownOffer")
	-- Every shipped id is a placeholder until the owner creates the offer (docs/features/shop.md).
	for _, list in { Monetization.GamePasses, Monetization.CoinPacks } do
		for name, offer in list :: { [string]: any } do
			assert(offer.Id == 0, `{name} ships a real id; ids are created and pasted by the owner`)
		end
	end
end
scripts.Offers = Offers
config.Monetization = monetization
-- end feature: robux

local function shop(cash: number?)
	local data = { Cash = cash or 0, Inventory = {} }
	local dataService = H.dataService(data)
	local market = H.spy()
	local telemetry = H.spy()
	local passes = { Owned = {} :: { [string]: boolean } }
	function passes.Owns(_self, _player, name: string): boolean
		return passes.Owned[name] == true
	end
	local packets = { BuyItem = {}, PromptOffer = {}, ShopOpened = { OnServerEvent = H.signal() } }
	local clock = H.clock(DAY * 200 + 60)
	local service = H.load("src/server/Services/ShopService/init.luau", {
		MarketplaceService = market,
		ReplicatedStorage = {
			Packets = packets,
			Utils = { DailyDeal = DailyDeal, RateLimit = RateLimit },
			Config = config,
		},
	}, { os = clock.os, script = scripts })
	service:Init({
		DataService = dataService,
		TelemetryService = telemetry,
		AchievementService = H.spy(),
		ComplianceService = H.spy(),
		GamePassService = passes,
	})
	service:Start()
	return service, data, market, telemetry, passes, packets, dataService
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
	local service, data, _, telemetry, _, packets, dataService = shop(0)
	local player = H.player()
	assert(packets.BuyItem.OnServerInvoke, "coin purchases are served")
	-- feature: robux
	assert(packets.PromptOffer.OnServerInvoke, "Robux prompts are served")
	-- end feature: robux
	packets.ShopOpened.OnServerEvent:Fire(player)
	local opened = calls(telemetry, "ShopStep")
	assert(#opened == 1 and opened[1][2] == "Opened", "opening the shop starts a shop funnel session")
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

-- feature: robux
-- Robux prompts: only a known, created offer the player does not own reaches MarketplaceService.
do
	local service, _, market, _, passes = shop()
	local player = H.player()
	assert(select(2, service:Prompt(player, "Product", "Coins550")) == "Soon")
	assert(select(2, service:Prompt(player, "Pass", "Nope")) == "UnknownOffer")
	assert(select(2, service:Prompt(player, "Robux", "Coins100")) == "UnknownOffer")
	assert(#market.Calls == 0, "refused requests never prompt")
	assert(service:Prompt(player, "Product", "Coins100"))
	assert(service:Prompt(player, "Pass", "DoubleCoins"))
	local product, pass = calls(market, "PromptProductPurchase"), calls(market, "PromptGamePassPurchase")
	assert(#product == 1 and product[1][1] == player and product[1][2] == 21)
	assert(#pass == 1 and pass[1][1] == player and pass[1][2] == 11)
	passes.Owned.DoubleCoins = true
	assert(select(2, service:Prompt(player, "Pass", "DoubleCoins")) == "AlreadyOwned")
	assert(#calls(market, "PromptGamePassPurchase") == 1)
end

-- A burst of Robux prompts is cut off too, and shares the budget with coin purchases.
do
	local service, data, market = shop(1000)
	local spammer = H.player(1)
	local refused = 0
	for _ = 1, 20 do
		local _, reason = service:Prompt(spammer, "Product", "Coins100")
		if reason == "TooFast" then
			refused += 1
		end
	end
	assert(refused >= 10, `only {refused} of 20 burst prompts were refused`)
	assert(#calls(market, "PromptProductPurchase") == 20 - refused)
	assert(select(2, service:Buy(spammer, "RedHat", 1e6)) == "TooFast", "buying shares the shop budget")
	assert(data.Inventory.RedHat == nil)
end
-- end feature: robux

-- Rate limit: a burst of shop requests from one player is cut off on the server, other players are not.
do
	local service, data, _, _, _, _, dataService = shop(1000)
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

-- feature: robux
-- Game passes: ownership comes from Roblox on the server, a purchase is granted and reported once.
local function passService(ownsOnJoin: boolean, checkFails: boolean?)
	local market = {
		PromptGamePassPurchaseFinished = H.signal(),
		Checks = 0,
	}
	function market.UserOwnsGamePassAsync(_self, _userId: number, passId: number): boolean
		market.Checks += 1
		if checkFails then
			error("throttled")
		end
		return ownsOnJoin and passId == 11
	end
	function market.GetProductInfoAsync(_self, _id: number, _infoType: any)
		return { PriceInRobux = 199 }
	end
	local players = { PlayerAdded = H.signal() }
	function players.GetPlayers()
		return {}
	end
	local telemetry = H.spy()
	local service = H.load("src/server/Services/GamePassService.luau", {
		MarketplaceService = market,
		Players = players,
		ReplicatedStorage = { Config = { Monetization = monetization } },
	}, {
		task = {
			spawn = function(callback, ...)
				callback(...)
			end,
			wait = function() end,
		},
		warn = function() end,
	})
	service:Init({ TelemetryService = telemetry })
	service:Start()
	return service, market, players, telemetry
end

do
	local service, _, players = passService(true)
	local player = H.player()
	player.Parent = players
	players.PlayerAdded:Fire(player)
	assert(service:Owns(player, "DoubleCoins"), "ownership is read from Roblox on join")
	assert(not service:Owns(player, "Vip"), "a placeholder pass is never owned")
end

do
	-- Roblox is down for longer than one round of retries when the player joins: the pass still arrives.
	local service, market, players = passService(true)
	local player, checks = H.player(), 0
	player.Parent = players
	function market.UserOwnsGamePassAsync(): boolean
		checks += 1
		if checks < 9 then
			error("outage")
		end
		return true
	end
	players.PlayerAdded:Fire(player)
	assert(service:Owns(player, "DoubleCoins"))
end

do
	local service, market, players, telemetry = passService(false)
	local player = H.player()
	player.Parent = players
	players.PlayerAdded:Fire(player)
	assert(not service:Owns(player, "DoubleCoins"))
	market.PromptGamePassPurchaseFinished:Fire(player, 11, false)
	assert(not service:Owns(player, "DoubleCoins"), "a cancelled prompt grants nothing")
	market.PromptGamePassPurchaseFinished:Fire(player, 99, true)
	assert(#calls(telemetry, "Purchase") == 0, "an unknown pass is ignored")
	-- Roblox now reports the pass as owned (the stub answers from ownsOnJoin, so flip it via a new check).
	function market.UserOwnsGamePassAsync(_self, _userId: number, _passId: number): boolean
		return true
	end
	market.PromptGamePassPurchaseFinished:Fire(player, 11, true)
	assert(service:Owns(player, "DoubleCoins"))
	market.PromptGamePassPurchaseFinished:Fire(player, 11, true)
	local purchases = calls(telemetry, "Purchase")
	assert(#purchases == 1, "a repeated finished event is not reported twice")
	assert(purchases[1][2] == "GamePass" and purchases[1][3] == "DoubleCoins" and purchases[1][4] == 199)
end

do
	-- The finished event says purchased but Roblox's own ownership check says no: nothing is granted.
	local service, market, players, telemetry = passService(false)
	local player = H.player()
	player.Parent = players
	market.PromptGamePassPurchaseFinished:Fire(player, 11, true)
	assert(not service:Owns(player, "DoubleCoins") and #calls(telemetry, "Purchase") == 0)
end

do
	-- The ownership check keeps failing: the server-side finished event is trusted so a buyer keeps the pass.
	local service, market, players, telemetry = passService(false, true)
	local player = H.player()
	player.Parent = players
	market.PromptGamePassPurchaseFinished:Fire(player, 11, true)
	assert(service:Owns(player, "DoubleCoins") and #calls(telemetry, "Purchase") == 1)
end
-- end feature: robux

-- TelemetryService:Purchase: one custom event per purchase, Robux or coins, printed in Studio.
do
	local function telemetry(studio: boolean)
		local logged = {}
		local printed = {}
		local analytics = setmetatable({}, {
			__index = function(_, method: string)
				return function(_self, ...)
					table.insert(logged, { Method = method, Args = { ... } })
				end
			end,
		})
		local service = H.load("src/server/Services/TelemetryService.luau", {
			AnalyticsService = analytics,
			HttpService = {
				GenerateGUID = function()
					return "guid"
				end,
			},
			Players = {
				PlayerAdded = H.signal(),
				PlayerRemoving = H.signal(),
				GetPlayers = function()
					return {}
				end,
			},
			RunService = {
				IsStudio = function()
					return studio
				end,
			},
			ReplicatedStorage = {
				Packets = {
					ShopOpened = { OnServerEvent = H.signal() },
					ScreenOpened = { OnServerEvent = H.signal() },
				},
				Packages = { Trove = H.trove() },
			},
		}, {
			print = function(text: string)
				table.insert(printed, text)
			end,
			-- Real enum items carry a Name; the harness's string enums do not.
			Enum = {
				AnalyticsCustomFieldKeys = setmetatable({}, {
					__index = function(_, key: string)
						return { Name = key }
					end,
				}),
			},
		})
		service:Init({ DataService = H.dataService({ Cash = 0 }) })
		return service, logged, printed
	end
	local live, logged = telemetry(false)
	local player = H.player()
	live:Purchase(player, "Product", "Coins550", 99)
	live:Purchase(player, "Item", "RedHat", 3)
	assert(#logged == 2 and logged[1].Method == "LogCustomEvent")
	local args = logged[1].Args
	assert(args[1] == player and args[2] == "Purchase" and args[3] == 99)
	local fields = args[4]
	assert(fields.CustomField01 == "Product" and fields.CustomField02 == "Coins550")
	local values = {}
	for _, value in fields do
		values[value] = true
	end
	assert(values.Product and values.Coins550 and values.Robux, "kind, sku and currency are sent")
	local coinFields = {}
	for _, value in logged[2].Args[4] do
		coinFields[value] = true
	end
	assert(
		coinFields.Item and coinFields.RedHat and coinFields.Coins,
		"a coin purchase reports the coin currency"
	)
	local studio, studioLogged, printed = telemetry(true)
	studio:Purchase(player, "GamePass", "DoubleCoins", 199)
	assert(#studioLogged == 0 and printed[1] == "[Analytics] purchase GamePass DoubleCoins 199 Robux")
end

print(
	"PASS shop offers, coin purchase, Robux prompt validation, rate limit, game pass ownership and purchase reports"
)
return true
