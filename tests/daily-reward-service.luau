--!strict
-- DailyRewardService loaded for real through the harness: the server clock decides the day.
local H = require("./lib/harness")

local DAY = 86400
local rewards = { 5, 10, 15 }

local function setup()
	local data = { Cash = 0, Daily = { LastClaimDay = 0, Streak = 0 } }
	local clock = H.clock(DAY * 100 + 3600)
	local notifications = H.spy()
	local service = H.load("src/server/Services/DailyRewardService.luau", {
		ReplicatedStorage = {
			Utils = { DailyReward = require("../src/shared/Utils/DailyReward") },
			Config = { GameConfig = { DailyRewards = rewards } },
			Packets = { ClaimDaily = {} },
		},
	}, { os = clock.os })
	service:Init({
		DataService = H.dataService(data),
		NotificationService = notifications,
		TelemetryService = H.spy(),
		AchievementService = H.spy(),
		TutorialService = H.spy(),
	})
	service:Start()
	return service, data, clock, notifications
end

do
	local service, data, _, notifications = setup()
	local claimed, coins = service:Claim(H.player())
	assert(claimed and coins == 5, "the first claim pays day 1")
	assert(data.Cash == 5 and data.Daily.Streak == 1 and data.Daily.LastClaimDay == 100)
	assert(#notifications.Calls == 1 and notifications.Calls[1].Method == "Send")
end

do
	local service, data, clock = setup()
	assert(service:Claim(H.player()))
	clock:Advance(DAY - 3601)
	local claimed, coins = service:Claim(H.player())
	assert(not claimed and coins == 0, "a second claim the same UTC day is refused")
	assert(data.Cash == 5 and data.Daily.Streak == 1)
end

do
	local service, data, clock = setup()
	assert(service:Claim(H.player()))
	clock:Advance(DAY)
	local _, coins = service:Claim(H.player())
	assert(coins == 10 and data.Daily.Streak == 2, "the next day extends the streak")
	clock:Advance(DAY * 2)
	local claimed, reset = service:Claim(H.player())
	assert(claimed and reset == 5 and data.Daily.Streak == 1, "a missed day resets the streak")
	assert(data.Cash == 20 and data.Daily.LastClaimDay == 103)
end

do
	local service = setup()
	local player = H.player()
	local ds = H.dataService({ Cash = 0, Daily = { LastClaimDay = 0, Streak = 0 } })
	ds.Loaded = false
	service:Init({ DataService = ds })
	local claimed, coins = service:Claim(player)
	assert(not claimed and coins == 0, "no claim before the data loads")
end

print("PASS daily reward service: claim, same-day refusal, streak extend and reset")
return true
