--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packet = require(ReplicatedStorage.Packet)

return {
	-- Asks the server to show the Roblox prompt for a Robux offer: (kind "Product" | "Pass", Monetization name).
	-- Replies (ok, reason). OfferService validates the offer.
	PromptOffer = Packet("PromptOffer", Packet.String, Packet.String)
		:Response(Packet.Boolean8, Packet.String)
		:RateLimit(3, 2),
}
