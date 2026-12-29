--!strict
-- QuestService loaded for real through the harness: progress from coins earned and the daily claim, completion
-- reported once, claim validated and paid once, daily reset by the server clock.
local H = require("../../lib/harness")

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
	{ Id = "Play", Kind = "Minutes", Goal = 2, Reward = 7, Title = "Play for 2 minutes", Icon = "Clock" },
}

local function setup()
	local data = {
		Cash = 0,
		Daily = { LastClaimDay = 0, Streak = 0 },
		Quests = { Day = 0, Progress = {}, Claimed = {} },
	}
	local clock = H.clock(DAY * 100 + 3600)
	local packets = { ClaimQuest = {} :: { [string]: any } }
	local service = H.load("src/server/Features/Quests/QuestService.luau", {
		ReplicatedStorage = {
			Features = {
				Quests = {
					Rules = require("../../../src/shared/Features/Quests/Rules"),
					Config = { Daily = quests },
					Packets = packets,
				},
			},
			Packages = { Trove = H.trove() },
			Utils = { Day = require("../../../src/shared/Utils/Day") },
		},
	}, { os = clock.os })
	local dataService = H.dataService(data)
	local telemetry = H.spy()
	local notifications = H.spy()
	service:Init({
		DataService = dataService,
		NotificationService = notifications,
		TelemetryService = telemetry,
	})
	service:Start()
	local player = H.player()
	dataService.PlayerLoaded:Fire(player, data)
	return {
		Service = service,
		Data = data,
		Clock = clock,
		DataService = dataService,
		Telemetry = telemetry,
		Notifications = notifications,
		Player = player,
		Packets = packets,
	}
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

-- The quest ids a telemetry event was reported with.
local function reported(spy, event: string): { string }
	local ids = {}
	for _, arguments in calls(spy, "Custom") do
		if arguments[2] == event then
			table.insert(ids, arguments[4])
		end
	end
	return ids
end

do
	-- Coins earned anywhere count; spending does not. Completion is reported once.
	local t = setup()
	t.DataService:AdjustCash(t.Player, 4)
	assert(t.Data.Quests.Day == 100 and t.Data.Quests.Progress.Coins == 4, "coins earned count")
	t.DataService:AdjustCash(t.Player, -2)
	assert(t.Data.Quests.Progress.Coins == 4, "spending does not count")
	t.DataService:AdjustCash(t.Player, 30)
	assert(t.Data.Quests.Progress.Coins == 10, "progress clamps at the goal")
	t.DataService:AdjustCash(t.Player, 5)
	local completed = reported(t.Telemetry, "QuestCompleted")
	assert(#completed == 1 and completed[1] == "Coins", "completion reported once through TelemetryService")
	assert(#calls(t.Notifications, "Send") == 1, "the player is told once")
end

do
	-- Claim: validated, paid once, reported; the payout itself is not counted as coins earned.
	local t = setup()
	local claim = t.Packets.ClaimQuest.OnServerInvoke
	assert(type(claim) == "function", "ClaimQuest bound in Start")
	local ok, coins = claim(t.Player, "Coins")
	assert(not ok and coins == 0, "an unfinished quest is refused")
	for _, bad in { 42, {}, "Nope", "" } do
		ok = claim(t.Player, bad)
		assert(not ok, `bad id {tostring(bad)} refused`)
	end
	t.DataService:AdjustCash(t.Player, 10)
	ok, coins = claim(t.Player, "Coins")
	assert(ok and coins == 20 and t.Data.Cash == 30, "a completed quest pays its reward")
	assert(t.Data.Quests.Claimed.Coins == true)
	ok, coins = claim(t.Player, "Coins")
	assert(not ok and coins == 0 and t.Data.Cash == 30, "a quest pays once")
	local claimed = reported(t.Telemetry, "QuestClaimed")
	assert(#claimed == 1 and claimed[1] == "Coins", "the claim is reported through TelemetryService")
	local economy = calls(t.Telemetry, "Economy")
	assert(#economy == 1 and economy[1][2] == "Source" and economy[1][3] == 20, "the payout is a coin source")
end

do
	-- The daily claim completes the Daily quest; the /reset command (LastClaimDay 0) does not.
	local t = setup()
	t.DataService:Set(t.Player, { "Daily" }, { LastClaimDay = 0, Streak = 0 })
	assert(t.Data.Quests.Progress.Daily == nil, "a reset is not a claim")
	t.DataService:Set(t.Player, { "Daily" }, { LastClaimDay = 100, Streak = 1 })
	assert(t.Data.Quests.Progress.Daily == 1, "today's daily claim counts")
	-- Minutes come from the service's own minute tick (Progress is the public entry for any kind).
	t.Service:Progress(t.Player, "Minutes", 1)
	t.Service:Progress(t.Player, "Minutes", 1)
	assert(t.Data.Quests.Progress.Play == 2 and #reported(t.Telemetry, "QuestCompleted") == 2)
end

do
	-- The next UTC day resets progress and claims, so the same quest can be done and claimed again.
	local t = setup()
	t.DataService:AdjustCash(t.Player, 10)
	assert(t.Packets.ClaimQuest.OnServerInvoke(t.Player, "Coins"))
	t.Clock:Advance(DAY)
	t.DataService:AdjustCash(t.Player, 3)
	assert(t.Data.Quests.Day == 101 and t.Data.Quests.Progress.Coins == 3, "a new day starts from zero")
	assert(next(t.Data.Quests.Claimed) == nil, "yesterday's claims are cleared")
	t.DataService:AdjustCash(t.Player, 7)
	local ok, coins = t.Packets.ClaimQuest.OnServerInvoke(t.Player, "Coins")
	assert(ok and coins == 20, "claimable again on the new day")
end

do
	-- No data, no progress and no claim.
	local t = setup()
	t.DataService.Loaded = false
	t.Service:Progress(t.Player, "Coins", 5)
	local ok, coins = t.Service:Claim(t.Player, "Coins")
	assert(not ok and coins == 0, "no claim before the data loads")
	t.Service:Destroy()
	assert(t.Packets.ClaimQuest.OnServerInvoke == nil, "Destroy unbinds the packet")
end

print(
	"PASS quest service: coins and daily claim progress, completion once, claim validated and paid once, reset"
)
return true
