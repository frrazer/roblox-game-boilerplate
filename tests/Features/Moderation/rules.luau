--!strict
-- Admin check, target search and ban durations. Pure rules.
-- Moderation
local Moderation = require("../../../src/server/Features/Moderation/AdminService/Moderation")
local admins = { UserIds = { 7 }, GroupId = 10, MinRank = 200 }
assert(Moderation.IsAdmin(7, admins, 1, 0) and Moderation.IsAdmin(1, admins, 1, 0))
assert(Moderation.IsAdmin(9, admins, 1, 200) and not Moderation.IsAdmin(9, admins, 1, 199))
assert(not Moderation.IsAdmin(9, { UserIds = {}, GroupId = 0, MinRank = 0 }, 1, 255))
local roster = {
	{ Name = "Builder", DisplayName = "Bob", UserId = 1 },
	{ Name = "Bobby", DisplayName = "Rob", UserId = 2 },
}
assert(Moderation.FindTarget(roster, "bob") == roster[1])
assert(Moderation.FindTarget(roster, "bui") == roster[1])
assert(Moderation.FindTarget(roster, "zz") == nil and Moderation.FindTarget(roster, nil) == nil)
local pair = { roster[2], { Name = "Bobcat", DisplayName = "C", UserId = 3 } }
assert((Moderation.FindTarget(pair, "bobc") :: any).UserId == 3)
assert(Moderation.FindTarget(pair, "bob") == nil)
-- A display name is anyone's choice: it never takes a username's place, and two alike name nobody.
local copies = {
	{ Name = "Copy", DisplayName = "Builder", UserId = 4 },
	roster[1],
	{ Name = "Other", DisplayName = "Copycat", UserId = 5 },
	{ Name = "Another", DisplayName = "Copycat", UserId = 6 },
}
assert(Moderation.FindTarget(copies, "builder") == roster[1])
assert(Moderation.FindTarget(copies, "copycat") == nil)
assert(
	Moderation.Duration("30m") == 1800
		and Moderation.Duration("2d") == 172800
		and Moderation.Duration("perm") == -1
)
assert(
	Moderation.Duration("0h") == nil and Moderation.Duration("x") == nil and Moderation.Duration(nil) == nil
)

print("PASS moderation rules")
return true
