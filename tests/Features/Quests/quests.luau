--!strict
-- Daily quest rules (src/shared/Features/Quests/Rules.luau): progress, completion, claim once, daily reset, and the
-- saved Quests field (PlayerData).
local DailyQuests = require("../../../src/shared/Features/Quests/Rules")
local PlayerData = require("../../lib/player-data")
local Quests = require("../../../src/shared/Features/Quests/Config")

local DAY = 86400
local quests = {
	{ Id = "Coins", Kind = "Coins", Goal = 10, Reward = 20, Title = "Earn 10 coins", Icon = "Coin" },
	{
		Id = "Daily",
		Kind = "Daily",
		Goal = 1,
		Reward = 5,
		Title = "Claim the daily reward",
		Icon = "Calendar",
	},
}
local empty = { Day = 0, Progress = {}, Claimed = {} }

assert(DailyQuests.Today(DAY * 7 + 5) == 7)
assert(DailyQuests.SecondsLeft(DAY * 7) == DAY and DailyQuests.SecondsLeft(DAY * 7 + DAY - 1) == 1)

-- A stale day starts fresh; today's state is kept as it is.
local fresh = DailyQuests.Current(empty, 100)
assert(fresh.Day == 100 and next(fresh.Progress) == nil and next(fresh.Claimed) == nil)
local kept = { Day = 100, Progress = { Coins = 3 }, Claimed = {} }
assert(DailyQuests.Current(kept, 100) == kept)

-- Progress adds up per kind, clamps at the goal and reports a quest once, when it completes.
local state, done = DailyQuests.Advance(empty, 100, quests, "Coins", 4)
assert(state.Day == 100 and state.Progress.Coins == 4 and #done == 0, "partial progress")
assert(empty.Day == 0 and next(empty.Progress) == nil, "Advance never mutates its input")
state, done = DailyQuests.Advance(state, 100, quests, "Coins", 50)
assert(state.Progress.Coins == 10 and #done == 1 and done[1].Id == "Coins", "completion clamps and reports")
local again
again, done = DailyQuests.Advance(state, 100, quests, "Coins", 5)
assert(again == state and #done == 0, "a completed quest takes no more progress")
again, done = DailyQuests.Advance(state, 100, quests, "Unknown", 5)
assert(again == state and #done == 0, "an unknown kind changes nothing")
for _, bad in { 0, -3, 0.5, 0 / 0, math.huge } do
	again = DailyQuests.Advance(state, 100, quests, "Coins", bad)
	assert(again == state, `amount {bad} refused`)
end

-- Claim: only a completed quest, only once a day.
local view = DailyQuests.View(state, 100, quests)
assert(view[1].Done and not view[1].Claimed and view[1].Progress == 10 and view[1].Goal == 10)
assert(not view[2].Done and view[2].Progress == 0)
assert(DailyQuests.Claim(state, 100, quests, "Daily") == nil, "an unfinished quest cannot be claimed")
assert(DailyQuests.Claim(state, 100, quests, "Nope") == nil, "an unknown quest cannot be claimed")
local claimed, quest = DailyQuests.Claim(state, 100, quests, "Coins")
assert(claimed and quest and quest.Reward == 20 and claimed.Claimed.Coins == true)
assert(state.Claimed.Coins == nil, "Claim never mutates its input")
assert(DailyQuests.Claim(claimed :: any, 100, quests, "Coins") == nil, "a quest pays once")
assert(DailyQuests.View(claimed :: any, 100, quests)[1].Claimed)

-- The next UTC day resets progress and claims.
assert(DailyQuests.Claim(claimed :: any, 101, quests, "Coins") == nil, "yesterday's progress is gone")
local nextDay = DailyQuests.View(claimed :: any, 101, quests)
assert(nextDay[1].Progress == 0 and not nextDay[1].Done and not nextDay[1].Claimed, "daily reset")
local reset = DailyQuests.Advance(claimed :: any, 101, quests, "Coins", 2)
assert(reset.Day == 101 and reset.Progress.Coins == 2 and next(reset.Claimed) == nil)

-- The shipped config: a few quests with unique ids, positive goals and rewards.
local ids = {}
assert(#Quests.Daily >= 3, "a few daily quests")
for _, entry in Quests.Daily do
	assert(not ids[entry.Id], `duplicate quest {entry.Id}`)
	ids[entry.Id] = true
	assert(entry.Goal >= 1 and entry.Goal % 1 == 0 and entry.Reward >= 1 and entry.Reward % 1 == 0)
	assert(#entry.Title > 0 and #entry.Icon > 0 and #entry.Kind > 0)
end

-- Saved field: valid shapes pass, broken ones are refused, old saves without it still load.
assert(PlayerData.Template.Quests.Day == 0)
assert(
	PlayerData.Validate({ Quests = { Day = 20000, Progress = { Coins = 3 }, Claimed = { Coins = true } } })
)
assert(PlayerData.Validate({ Cash = 0 }))
for _, bad in
	{
		"x",
		{ Day = -1 },
		{ Day = 1, Progress = { Coins = -1 } },
		{ Day = 1, Progress = { Coins = "1" } },
		{ Day = 1, Claimed = { Coins = 1 } },
		{ Day = 1, Progress = "x" },
	}
do
	assert(not PlayerData.Validate({ Quests = bad }))
end

print("PASS quests: progress, completion once, claim once, daily reset, config, saved field")
return true
