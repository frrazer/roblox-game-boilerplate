--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packet = require(ReplicatedStorage.Packet)

return {
	-- (pet id, true equips / false unequips one copy). Replies (ok, Pets.Rules result).
	EquipPet = Packet("EquipPet", Packet.String, Packet.Boolean8)
		:Response(Packet.Boolean8, Packet.String)
		:RateLimit(5, 1),
}
