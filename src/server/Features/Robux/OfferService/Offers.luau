--!strict

-- Pure rules for Robux offers (Features/Robux/Monetization): which client prompt requests may reach MarketplaceService.
-- No services, no instances; tested in tests/Features/Robux/offers.luau.
export type Kind = "Product" | "Pass"
export type Result = "Ok" | "UnknownOffer" | "Soon" | "AlreadyOwned"

local Offers = {}

local function listOf(monetization: any, kind: any): { [string]: { Id: number } }?
	if kind == "Product" then
		return monetization.CoinPacks
	elseif kind == "Pass" then
		return monetization.GamePasses
	end
	return nil
end

-- kind and name come from the client. Returns the result and, when "Ok", the Roblox id to prompt.
-- owns(name) says whether the player already owns that game pass (GamePassService:Owns).
function Offers.Check(
	monetization: any,
	kind: any,
	name: any,
	owns: (name: string) -> boolean
): (Result, number)
	local list = listOf(monetization, kind)
	local offer = if list and type(name) == "string" then rawget(list, name) else nil
	if type(offer) ~= "table" then
		return "UnknownOffer", 0
	end
	-- Id 0 is a placeholder: the offer is not created on the Creator Dashboard yet.
	if offer.Id == 0 then
		return "Soon", 0
	end
	if kind == "Pass" and owns(name) then
		return "AlreadyOwned", 0
	end
	return "Ok", offer.Id
end

return Offers
