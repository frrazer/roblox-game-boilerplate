--!strict

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local Products = require(script.Products)

local PurchaseService = { Name = "PurchaseService", Dependencies = { "DataService", "TelemetryService" } }
local registry: { [string]: any } = {}
-- Roblox may deliver a receipt more than once, on any server, concurrently: the grant runs only for a PurchaseId
-- the profile has not recorded, the id is recorded right after the grant (no yield between), and PurchaseGranted
-- is returned only once a save holds both.
local function processReceipt(receipt: { [string]: any }): Enum.ProductPurchaseDecision
	local purchaseId = receipt.PurchaseId
	if
		type(purchaseId) ~= "string"
		or purchaseId == ""
		or type(receipt.PlayerId) ~= "number"
		or type(receipt.ProductId) ~= "number"
	then
		warn("[PurchaseService] Malformed receipt refused")
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local dataService = registry.DataService
	local data = player and dataService:GetData(player)
	if not player or not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if data.Receipts[purchaseId] == nil then
		local grant = Products[receipt.ProductId]
		if not grant then
			warn(`[PurchaseService] No grant for product {receipt.ProductId}`)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local ok, granted = pcall(grant, player, registry)
		if not ok then
			warn(`[PurchaseService] Grant for product {receipt.ProductId} failed: {granted}`)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		if granted ~= true or dataService:GetData(player) ~= data then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		-- shortcut: receipts stay in the profile; move to a durable ledger before reaching profile size limits.
		data.Receipts[purchaseId] = os.time()
		local spent = receipt.CurrencySpent
		registry.TelemetryService:Purchase(
			player,
			"Product",
			tostring(receipt.ProductId),
			if type(spent) == "number" then spent else 0
		)
	end
	local saved = dataService:WaitForSave(player, function(snapshot: any)
		return type(snapshot.Receipts) == "table" and snapshot.Receipts[purchaseId] ~= nil
	end)
	return if saved
		then Enum.ProductPurchaseDecision.PurchaseGranted
		else Enum.ProductPurchaseDecision.NotProcessedYet
end

function PurchaseService.Init(_self: any, services: { [string]: any })
	registry = services
end

function PurchaseService.Start(_self: any)
	MarketplaceService.ProcessReceipt = processReceipt
end

function PurchaseService.Destroy(_self: any)
	MarketplaceService.ProcessReceipt = nil :: any
end

return PurchaseService
