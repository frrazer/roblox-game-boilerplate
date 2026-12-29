--!strict
-- DailyRewardService loaded for real through the harness: the server clock decides the day.
local H = require("../../lib/harness")

local DAY = 86400
local rewards = { 5, 10, 15 }

local function setup()
	local data = { Cash = 0, Daily = { LastClaimDay = 0, Streak = 0 } }
	local clock = H.clock(DAY * 100 + 3600)
	local notifications = H.spy()
	local telemetry = H.spy()
	local packets = { ClaimDaily = {} :: { [string]: any } }
	local service = H.load("src/server/Features/Daily/DailyRewardService.luau", {
		ReplicatedStorage = {
			Features = {
				Daily = {
					Rules = require("../../../src/shared/Features/Daily/Rules"),
					Config = { Rewards = rewards },
					Packets = packets,
				},
			},
		},
	}, { os = clock.os })
	service:Init({
		DataService = H.dataService(data),
		NotificationService = notifications,
		TelemetryService = telemetry,
		AchievementService = H.spy(),
	})
	service:Start()
	return service, data, clock, notifications, telemetry, packets
end

local function calls(spy, method: string): { { any } }
	local found = {}
	for _, call in spy.Calls do
		if call.Method == method then
			table.insert(found, call.Args)
		end
	end
	return found
end

do
	local service, data, _, notifications, telemetry = setup()
	local claimed, coins = service:Claim(H.player())
	assert(claimed and coins == 5, "the first claim pays day 1")
	assert(data.Cash == 5 and data.Daily.Streak == 1 and data.Daily.LastClaimDay == 100)
	assert(#notifications.Calls == 1 and notifications.Calls[1].Method == "Send")
	local reported = calls(telemetry, "Custom")
	assert(
		#reported == 1 and reported[1][2] == "DailyClaimed" and reported[1][3] == 1,
		"the claim is reported through TelemetryService"
	)
	local economy = calls(telemetry, "Economy")
	assert(#economy == 1 and economy[1][2] == "Source" and economy[1][3] == 5, "the reward is a coin source")
end

do
	-- The client request goes through the same validated claim; a refused claim reports nothing.
	local _, data, _, _, telemetry, packets = setup()
	local claim = packets.ClaimDaily.OnServerInvoke
	assert(type(claim) == "function", "ClaimDaily bound in Start")
	assert(claim(H.player()))
	assert(not claim(H.player()))
	assert(#calls(telemetry, "Custom") == 1 and data.Cash == 5, "a refused claim pays and reports nothing")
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

print("PASS daily reward service: claim reported, same-day refusal, streak extend and reset")
return true
