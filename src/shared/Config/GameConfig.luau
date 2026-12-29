--!strict

-- The core's settings. A feature's live in its own shared Config module (src/shared/Features/<Name>/Config.luau).
return table.freeze({
	Name = "Roblox House Starter",
	Coin = table.freeze({
		Value = 1,
		RespawnSeconds = 10,
	}),
	-- Default character speed; equipped items may raise it (Features/Inventory/Catalog).
	WalkSpeed = 16,
	-- Extra coin share for Roblox Premium members (also raises Premium engagement payouts).
	PremiumBonus = 0.1,
})
