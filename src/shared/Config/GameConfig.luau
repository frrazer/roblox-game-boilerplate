--!strict

-- Each removable feature's settings sit in its marked block (tools/features/features.json).
return table.freeze({
	Name = "Roblox House Starter",
	Coin = table.freeze({
		Value = 1,
		RespawnSeconds = 10,
	}),
	-- Default character speed; equipped items may raise it (ShopCatalog Effect.WalkSpeed).
	WalkSpeed = 16,
	-- Extra coin share for Roblox Premium members (also raises Premium engagement payouts).
	PremiumBonus = 0.1,
	-- feature: daily
	-- Coins granted per streak day; the cycle restarts after the last entry.
	DailyRewards = table.freeze({ 5, 10, 15, 20, 25, 30, 50 }),
	-- end feature: daily
	-- feature: shop
	-- Share of the price taken off the shop's daily deal (Utils/DailyDeal).
	ShopDealDiscount = 0.3,
	-- end feature: shop
	-- feature: leaderboard
	-- Global top list (LeaderboardService): the PlayerData number ranked and how often it refreshes.
	Leaderboard = table.freeze({
		Stat = "Cash",
		Size = 10,
		RefreshSeconds = 60,
	}),
	-- end feature: leaderboard
	-- feature: rewards
	-- Community rewards (CommunityService). GroupId 0 hides the group reward.
	Community = table.freeze({
		GroupId = 0,
		GroupReward = 100,
		-- Extra coin share per friend in the same server, capped at MaxFriends.
		FriendBonus = 0.1,
		MaxFriends = 3,
	}),
	-- end feature: rewards
	-- feature: playtime
	-- Gifts for staying in one session; each claimable once per session after Minutes of play.
	PlaytimeGifts = table.freeze({
		table.freeze({ Minutes = 5, Coins = 25 }),
		table.freeze({ Minutes = 15, Coins = 50 }),
		table.freeze({ Minutes = 30, Coins = 100 }),
	}),
	-- end feature: playtime
})
