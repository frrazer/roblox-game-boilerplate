--!strict
-- Robux offers through the harness: the prompt check (Offers, pure), OfferService prompts and GamePassService
-- ownership. No real prompt or purchase happens: MarketplaceService is a stub.
local H = require("../../lib/harness")
local RateLimit = require("../../../src/shared/Utils/RateLimit")
local Offers = require("../../../src/server/Features/Robux/OfferService/Offers")
local Monetization = require("../../../src/shared/Features/Robux/Monetization")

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

local function offers()
	local market = H.spy()
	local passes = { Owned = {} :: { [string]: boolean } }
	function passes.Owns(_self, _player, name: string): boolean
		return passes.Owned[name] == true
	end
	local service = H.load("src/server/Features/Robux/OfferService/init.luau", {
		MarketplaceService = market,
		ReplicatedStorage = {
			Features = { Robux = { Monetization = monetization, Packets = { PromptOffer = {} } } },
			Utils = { RateLimit = RateLimit },
		},
	}, { script = { Offers = Offers } })
	service:Init({ DataService = H.dataService({}), GamePassService = passes })
	service:Start()
	return service, market, passes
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

-- Robux prompts: only a known, created offer the player does not own reaches MarketplaceService.
do
	local service, market, passes = offers()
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

-- A burst of prompts from one player is cut off on the server.
do
	local service, market = offers()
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
end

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
	local service = H.load("src/server/Features/Robux/GamePassService.luau", {
		MarketplaceService = market,
		Players = players,
		ReplicatedStorage = { Features = { Robux = { Monetization = monetization } } },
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

print("PASS robux offers: prompts validated and rate-limited, game pass ownership and reports")
return true
