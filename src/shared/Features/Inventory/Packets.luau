--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packet = require(ReplicatedStorage.Packet)

return {
	-- "" unequips. Replies (ok, reason).
	Equip = Packet("Equip", Packet.String):Response(Packet.Boolean8, Packet.String):RateLimit(5, 1),
}
