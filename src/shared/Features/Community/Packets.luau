--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packet = require(ReplicatedStorage.Packet)

return {
	-- Replies (ok, message to show).
	ClaimGroupReward = Packet("ClaimGroupReward"):Response(Packet.Boolean8, Packet.String):RateLimit(2, 5),
}
