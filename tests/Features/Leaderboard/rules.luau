--!strict
-- The ranking merge. Pure rules.
-- Leaderboard merge: live values win, highest first, ties by UserId, capped
local Ranking = require("../../../src/server/Features/Leaderboard/LeaderboardService/Ranking")
local top = Ranking.Merge(
	{ { UserId = 1, Name = "a", Value = 50 }, { UserId = 2, Name = "b", Value = 40 } },
	{ { UserId = 2, Name = "b", Value = 90 }, { UserId = 3, Name = "c", Value = 50 } },
	2
)
assert(#top == 2 and top[1].UserId == 2 and top[1].Value == 90 and top[2].UserId == 1)
-- Leaderboard ties and short lists
local tied = Ranking.Merge(
	{ { UserId = 9, Name = "z", Value = 5 } },
	{ { UserId = 3, Name = "c", Value = 5 } },
	10
)
assert(#tied == 2 and tied[1].UserId == 3 and tied[2].UserId == 9)

print("PASS leaderboard rules")
return true
