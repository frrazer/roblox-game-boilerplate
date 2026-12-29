--!strict
-- The friend bonus of coin pickups: a share per friend in the server, up to MaxFriends.
local H = require("../../lib/harness")
local Config = require("../../../src/shared/Features/Community/Config")

local service = H.load("src/server/Features/Community/CommunityService.luau", {
	ReplicatedStorage = {
		Features = { Community = { Config = Config, Packets = {} } },
		Packages = { Trove = H.trove() },
	},
})
local player = H.player()
assert(service:FriendBonus(player) == 0, "nobody counted yet")
player:SetAttribute("FriendsInServer", 1)
assert(service:FriendBonus(player) == Config.FriendBonus)
player:SetAttribute("FriendsInServer", Config.MaxFriends + 5)
assert(service:FriendBonus(player) == Config.MaxFriends * Config.FriendBonus, "capped")

print("PASS friend bonus: per friend, capped")
return true
