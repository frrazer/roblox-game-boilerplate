--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packet = require(ReplicatedStorage.Packet)

return {
	-- Replies (ok, message to show). Tight limit: codes must not be brute-forced.
	RedeemCode = Packet("RedeemCode", Packet.String)
		:Response(Packet.Boolean8, Packet.String)
		:RateLimit(3, 10),
}
