--!strict

-- Robux prompts (PromptOffer): validated against Monetization and what the player owns before Roblox's prompt opens; the
-- packet limits how often. Nothing is granted here: PurchaseService (receipts) and GamePassService (passes) grant once
-- Roblox confirms the payment.
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Monetization = require(ReplicatedStorage.Features.Robux.Monetization)
local Packets = require(ReplicatedStorage.Features.Robux.Packets)
local Offers = require(script.Offers)

local OfferService = { Name = "OfferService", Dependencies = { "GamePassService" } }
local services: { [string]: any } = {}

function OfferService.Prompt(_self: any, player: Player, kind: any, name: any): (boolean, string)
	local result, id = Offers.Check(Monetization, kind, name, function(passName: string): boolean
		return services.GamePassService:Owns(player, passName)
	end)
	if result ~= "Ok" then
		return false, result
	end
	local promptFor = if kind == "Pass"
		then MarketplaceService.PromptGamePassPurchase
		else MarketplaceService.PromptProductPurchase
	local ok, problem = pcall(promptFor, MarketplaceService, player, id)
	if not ok then
		warn(`[OfferService] Prompt for {kind} {name} failed: {problem}`)
		return false, "PromptFailed"
	end
	return true, "Ok"
end

function OfferService.Init(_self: any, registry: { [string]: any })
	services = registry
end

function OfferService.Start(_self: any)
	Packets.PromptOffer.OnServerInvoke = function(
		player: Player,
		kind: string,
		name: string
	): (boolean, string)
		return OfferService:Prompt(player, kind, name)
	end
end

function OfferService.Destroy(_self: any)
	Packets.PromptOffer.OnServerInvoke = nil
end

return OfferService
