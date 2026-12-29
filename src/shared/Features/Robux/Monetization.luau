--!strict

-- Roblox ids for paid items. Every id below is a PLACEHOLDER (0 = not created yet): the offer stays inert, the
-- shop shows "Soon" and the server refuses to prompt it (tests/Features/Robux/offers.luau fails if a real id ships in the starter).
-- A game creates its passes and products on the Creator Dashboard of each experience (test and prod have
-- different ids, see docs/release.md) and pastes the ids here; that needs the owner's authorization.
-- Robux prices are read from Roblox at runtime, never hard-coded. Shop sections: docs/features/shop.md.
export type GamePass = { Id: number, Name: string, Description: string, Icon: string, Order: number }
export type CoinPack = {
	Id: number,
	Coins: number,
	Order: number,
	Icon: string,
	Badge: string?,
	Bonus: string?,
}
export type Monetization = {
	GamePasses: { [string]: GamePass },
	-- Developer products that grant coins; granted by PurchaseService/Products.luau.
	CoinPacks: { [string]: CoinPack },
}

local gamePasses: { [string]: GamePass } = {
	DoubleCoins = {
		Id = 0, -- PLACEHOLDER
		Name = "2x Coins",
		Description = "Double every coin you pick up. Forever.",
		Icon = "rbxassetid://112941121204301",
		Order = 1,
	},
}

-- Tiered packs: the badges and bonus labels anchor the bigger packs as better value.
local coinPacks: { [string]: CoinPack } = {
	Coins100 = { Id = 0, Coins = 100, Order = 1, Icon = "rbxassetid://72238438044137" }, -- PLACEHOLDER id
	Coins550 = {
		Id = 0, -- PLACEHOLDER
		Coins = 550,
		Order = 2,
		Icon = "rbxassetid://117225025598542",
		Badge = "POPULAR",
		Bonus = "+10% bonus",
	},
	Coins1800 = {
		Id = 0, -- PLACEHOLDER
		Coins = 1800,
		Order = 3,
		Icon = "rbxassetid://84768476398952",
		Badge = "BEST VALUE",
		Bonus = "+20% bonus",
	},
}

local Monetization: Monetization = table.freeze({
	GamePasses = table.freeze(gamePasses),
	CoinPacks = table.freeze(coinPacks),
})

return Monetization
