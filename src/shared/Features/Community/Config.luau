--!strict

-- Community rewards (CommunityService). GroupId 0 hides the group reward.
return table.freeze({
	GroupId = 0,
	GroupReward = 100,
	-- Extra coin share per friend in the same server, capped at MaxFriends.
	FriendBonus = 0.1,
	MaxFriends = 3,
})
