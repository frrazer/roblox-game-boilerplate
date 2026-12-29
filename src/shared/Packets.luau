--!strict

local Packet = require(script.Parent.Packet)

-- Each removable feature's packets sit in its marked block (tools/features/features.json).
local Packets = {
	Ping = Packet("Ping"):Response(Packet.NumberF64):RateLimit(5, 1),
	-- Analytics only: the name of a screen UIController opened (TelemetryService drops unknown names).
	-- Several screens open together at boot, hence the burst.
	ScreenOpened = Packet("ScreenOpened", Packet.String):RateLimit(10, 2),
	-- Server to client only; the limit only bounds clients that fire it anyway.
	Notify = Packet("Notify", Packet.String):RateLimit(1, 1),
	-- feature: shop
	-- (item id, the price shown to the player). Replies (ok, reason).
	BuyItem = Packet("BuyItem", Packet.String, Packet.NumberF64)
		:Response(Packet.Boolean8, Packet.String)
		:RateLimit(5, 1),
	-- Analytics and the tutorial only: tells the server the shop screen opened.
	ShopOpened = Packet("ShopOpened"):RateLimit(2, 1),
	-- end feature: shop
	-- feature: robux
	-- Asks the server to show the Roblox prompt for a Robux offer: (kind "Product" | "Pass", Monetization name).
	-- Replies (ok, reason). ShopService validates the offer and rate-limits it again per player.
	PromptOffer = Packet("PromptOffer", Packet.String, Packet.String)
		:Response(Packet.Boolean8, Packet.String)
		:RateLimit(3, 2),
	-- end feature: robux
	-- feature: daily
	ClaimDaily = Packet("ClaimDaily"):Response(Packet.Boolean8, Packet.NumberU16):RateLimit(2, 1),
	-- end feature: daily
	-- feature: quests
	-- Claims a completed daily quest by Config/Quests id; replies (ok, coins).
	ClaimQuest = Packet("ClaimQuest", Packet.String)
		:Response(Packet.Boolean8, Packet.NumberU16)
		:RateLimit(3, 1),
	-- end feature: quests
	-- feature: settings
	SetSetting = Packet("SetSetting", Packet.String, Packet.NumberF32):RateLimit(10, 1),
	-- end feature: settings
	-- feature: inventory
	-- "" unequips. Replies (ok, reason).
	Equip = Packet("Equip", Packet.String):Response(Packet.Boolean8, Packet.String):RateLimit(5, 1),
	-- end feature: inventory
	-- feature: pets
	-- (pet id, true equips / false unequips one copy). Replies (ok, Pets.Rules result).
	EquipPet = Packet("EquipPet", Packet.String, Packet.Boolean8)
		:Response(Packet.Boolean8, Packet.String)
		:RateLimit(5, 1),
	-- end feature: pets
	-- feature: rewards
	-- Replies (ok, message to show). Tight limit: codes must not be brute-forced.
	RedeemCode = Packet("RedeemCode", Packet.String)
		:Response(Packet.Boolean8, Packet.String)
		:RateLimit(3, 10),
	ClaimGroupReward = Packet("ClaimGroupReward"):Response(Packet.Boolean8, Packet.String):RateLimit(2, 5),
	-- end feature: rewards
	-- feature: playtime
	-- Claims the next playtime gift; replies (ok, coins).
	ClaimPlaytimeGift = Packet("ClaimPlaytimeGift")
		:Response(Packet.Boolean8, Packet.NumberU16)
		:RateLimit(2, 2),
	-- end feature: playtime
	-- feature: errors
	-- Client script errors for ErrorReportService; the limit keeps a looping error from flooding.
	ReportError = Packet("ReportError", Packet.String):RateLimit(3, 10),
	-- end feature: errors
}

return Packets
