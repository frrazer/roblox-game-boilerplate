--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packet = require(ReplicatedStorage.Packet)

return {
	-- Claims a completed daily quest by Config/Quests id; replies (ok, coins).
	ClaimQuest = Packet("ClaimQuest", Packet.String)
		:Response(Packet.Boolean8, Packet.NumberU16)
		:RateLimit(3, 1),
}
