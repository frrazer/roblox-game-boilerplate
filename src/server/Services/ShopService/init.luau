--!strict

-- Every shop request from a client lands here: coin purchases (BuyItem) and Robux prompts (PromptOffer). Each is
-- validated against config and the player's data and rate-limited per player before anything happens; Robux
-- rewards are granted by PurchaseService (receipts) and GamePassService (passes), never on a client request.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packets = require(ReplicatedStorage.Packets)
local DailyDeal = require(ReplicatedStorage.Utils.DailyDeal)
local RateLimit = require(ReplicatedStorage.Utils.RateLimit)
local GameConfig = require(ReplicatedStorage.Config.GameConfig)
local ShopCatalog = require(ReplicatedStorage.Config.ShopCatalog)
local Purchasing = require(script.Purchasing)
-- feature: robux
local MarketplaceService = game:GetService("MarketplaceService")
local Monetization = require(ReplicatedStorage.Config.Monetization)
local Offers = require(script.Offers)
-- end feature: robux

-- One budget per player shared by every shop request, on top of each packet's own limit.
local REQUESTS, WINDOW = 6, 3

local ShopService = {
	Name = "ShopService",
	Dependencies = { "DataService", "TelemetryService", "ComplianceService" },
	-- Removable features (tools/features/features.json): the FirstPurchase badge and Robux pass ownership.
	Optional = { "AchievementService", "GamePassService" },
}
local services: { [string]: any } = {}
local limiter = RateLimit.new(REQUESTS, WINDOW)
local opened: { Disconnect: (self: any) -> () }? = nil

-- confirmedPrice: the price the player saw. A higher server price (the deal just ended) refuses the purchase.
function ShopService.Buy(_self: any, player: Player, itemId: any, confirmedPrice: any): (boolean, string)
	if not limiter:Allow(player) then
		return false, "TooFast"
	end
	local dataService = services.DataService
	local data = dataService:GetData(player)
	if not data then
		return false, "NotLoaded"
	end
	-- The server clock decides which item is on deal; the client only displays it.
	local day = DailyDeal.Today(os.time())
	local function priceOf(item: any): number
		return DailyDeal.Price(item, day, ShopCatalog.Items, GameConfig.ShopDealDiscount)
	end
	local item = if type(itemId) == "string" then ShopCatalog.ById[itemId] else nil
	if item and item.Random and not services.ComplianceService:RandomItemsAllowed(player) then
		return false, "Unavailable"
	end
	local result = Purchasing.Check(data, ShopCatalog.ById, itemId, priceOf)
	if result ~= "Ok" then
		return false, result
	end
	local price = priceOf(ShopCatalog.ById[itemId])
	-- NaN fails the comparison, so it is refused too.
	if type(confirmedPrice) ~= "number" or not (confirmedPrice >= price) then
		return false, "PriceChanged"
	end
	-- No yield between the check and both writes, so the price cannot be spent twice.
	if not dataService:AdjustCash(player, -price) then
		return false, "NotEnoughCash"
	end
	dataService:Set(player, { "Inventory", itemId }, true)
	local telemetry = services.TelemetryService
	telemetry:Economy(player, "Sink", price, Enum.AnalyticsEconomyTransactionType.Shop, itemId)
	telemetry:Purchase(player, "Item", itemId, price)
	telemetry:ShopStep(player, "Purchased", itemId)
	telemetry:Onboarding(player, "FirstPurchase")
	local achievements = services.AchievementService
	if achievements then
		achievements:Award(player, "FirstPurchase")
	end
	return true, "Ok"
end

-- feature: robux
-- Shows the Roblox purchase prompt for a created offer the player may buy. The prompt is the only effect:
-- the reward arrives through ProcessReceipt or the pass purchase event once Roblox confirms payment.
function ShopService.Prompt(_self: any, player: Player, kind: any, name: any): (boolean, string)
	if not limiter:Allow(player) then
		return false, "TooFast"
	end
	local result, id = Offers.Check(Monetization, kind, name, function(passName: string): boolean
		local passes = services.GamePassService
		return passes ~= nil and passes:Owns(player, passName)
	end)
	if result ~= "Ok" then
		return false, result
	end
	local promptFor = if kind == "Pass"
		then MarketplaceService.PromptGamePassPurchase
		else MarketplaceService.PromptProductPurchase
	local ok, problem = pcall(promptFor, MarketplaceService, player, id)
	if not ok then
		warn(`[ShopService] Prompt for {kind} {name} failed: {problem}`)
		return false, "PromptFailed"
	end
	return true, "Ok"
end
-- end feature: robux

function ShopService.Init(_self: any, registry: { [string]: any })
	services = registry
end

function ShopService.Start(_self: any)
	Packets.BuyItem.OnServerInvoke = function(
		player: Player,
		itemId: string,
		confirmedPrice: number
	): (boolean, string)
		return ShopService:Buy(player, itemId, confirmedPrice)
	end
	-- feature: robux
	Packets.PromptOffer.OnServerInvoke = function(
		player: Player,
		kind: string,
		name: string
	): (boolean, string)
		return ShopService:Prompt(player, kind, name)
	end
	-- end feature: robux
	-- Analytics only: the onboarding step and the start of a shop funnel session.
	opened = Packets.ShopOpened.OnServerEvent:Connect(function(player: Player)
		local telemetry = services.TelemetryService
		telemetry:Onboarding(player, "OpenedShop")
		telemetry:ShopStep(player, "Opened")
	end) :: any
	-- PlayerLoaded/PlayerReleasing stay connected: DataService releases everyone after our Destroy and
	-- disconnects them itself (docs/architecture.md, Player data).
	services.DataService.PlayerReleasing:Connect(function(player: Player)
		limiter:Remove(player)
	end)
end

function ShopService.Destroy(_self: any)
	Packets.BuyItem.OnServerInvoke = nil
	-- feature: robux
	Packets.PromptOffer.OnServerInvoke = nil
	-- end feature: robux
	if opened then
		opened:Disconnect()
		opened = nil
	end
end

return ShopService
