--!strict

-- Daily quests (QuestService, Screens/Quests.luau, docs/features/daily-and-quests.md). All of them are offered
-- every UTC day and reset at midnight UTC. Kind is what advances a quest: "Coins" (coins earned, quest payouts
-- excluded), "Minutes" (minutes played), "Daily" (the daily reward claimed); a game adds its own kinds through
-- QuestService:Progress. Icon is a UI Theme icon name. Append new quests; an Id is saved, never rename it.
local Quests = {
	Daily = {
		table.freeze({
			Id = "Coins",
			Kind = "Coins",
			Goal = 25,
			Reward = 25,
			Title = "Earn 25 coins",
			Icon = "Coin",
		}),
		table.freeze({
			Id = "Play",
			Kind = "Minutes",
			Goal = 10,
			Reward = 40,
			Title = "Play for 10 minutes",
			Icon = "Clock",
		}),
		table.freeze({
			Id = "Daily",
			Kind = "Daily",
			Goal = 1,
			Reward = 10,
			Title = "Claim your daily reward",
			Icon = "Calendar",
		}),
	},
}
table.freeze(Quests.Daily)

return table.freeze(Quests)
