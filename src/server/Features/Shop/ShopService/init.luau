--!strict

-- Coin purchases (BuyItem): validated against the catalog and the player's data and rate-limited per player before
-- anything happens. Robux offers are the Robux feature's.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packets = require(ReplicatedStorage.Features.Shop.Packets)
local DailyDeal = require(ReplicatedStorage.Features.Shop.DailyDeal)
local Day = require(ReplicatedStorage.Utils.Day)
local RateLimit = require(ReplicatedStorage.Utils.RateLimit)
local Config = require(ReplicatedStorage.Features.Shop.Config)
local ShopCatalog = require(ReplicatedStorage.Features.Inventory.Catalog)
local Purchasing = require(script.Purchasing)

-- One budget per player, on top of the packet's own limit.
local REQUESTS, WINDOW = 6, 3

local ShopService = {
	Name = "ShopService",
	Dependencies = { "DataService", "TelemetryService", "ComplianceService" },
	-- The FirstPurchase badge, when the game keeps badges.
	Optional = { "AchievementService" },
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
	local day = Day.Today(os.time())
	local function priceOf(item: any): number
		return DailyDeal.Price(item, day, ShopCatalog.Items, Config.DealDiscount)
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
	telemetry:Funnel(player, "Shop", 2, "Purchased", itemId)
	telemetry:Onboarding(player, "FirstPurchase")
	local achievements = services.AchievementService
	if achievements then
		achievements:Award(player, "FirstPurchase")
	end
	return true, "Ok"
end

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
	-- Analytics only: the onboarding step and the start of a shop funnel session.
	opened = Packets.ShopOpened.OnServerEvent:Connect(function(player: Player)
		local telemetry = services.TelemetryService
		telemetry:Onboarding(player, "OpenedShop")
		telemetry:Funnel(player, "Shop", 1, "Opened")
	end) :: any
	-- PlayerLoaded/PlayerReleasing stay connected: DataService releases everyone after our Destroy and
	-- disconnects them itself (docs/architecture.md, Player data).
	services.DataService.PlayerReleasing:Connect(function(player: Player)
		limiter:Remove(player)
	end)
end

function ShopService.Destroy(_self: any)
	Packets.BuyItem.OnServerInvoke = nil
	if opened then
		opened:Disconnect()
		opened = nil
	end
end

return ShopService
