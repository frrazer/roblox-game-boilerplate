--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packet = require(ReplicatedStorage.Packet)

return {
	-- (item id, the price shown to the player). Replies (ok, reason).
	BuyItem = Packet("BuyItem", Packet.String, Packet.NumberF64)
		:Response(Packet.Boolean8, Packet.String)
		:RateLimit(5, 1),
	-- Analytics and the tutorial only: tells the server the shop screen opened.
	ShopOpened = Packet("ShopOpened"):RateLimit(2, 1),
}
