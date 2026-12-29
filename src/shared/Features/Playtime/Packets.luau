--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packet = require(ReplicatedStorage.Packet)

return {
	-- Claims the next playtime gift; replies (ok, coins).
	ClaimPlaytimeGift = Packet("ClaimPlaytimeGift")
		:Response(Packet.Boolean8, Packet.NumberU16)
		:RateLimit(2, 2),
}
