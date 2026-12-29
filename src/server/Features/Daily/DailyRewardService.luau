--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DailyReward = require(ReplicatedStorage.Features.Daily.Rules)
local Config = require(ReplicatedStorage.Features.Daily.Config)
local Packets = require(ReplicatedStorage.Features.Daily.Packets)

local DailyRewardService = {
	Name = "DailyRewardService",
	Dependencies = { "DataService", "NotificationService", "TelemetryService" },
	-- The Streak7 badge, when the game keeps badges.
	Optional = { "AchievementService" },
}
local services: { [string]: any } = {}

function DailyRewardService.Init(_self: any, registry: { [string]: any })
	services = registry
end

-- Returns (claimed, coins). The server clock decides the day, never the client.
function DailyRewardService.Claim(_self: any, player: Player): (boolean, number)
	local dataService = services.DataService
	local data = dataService:GetData(player)
	if not data then
		return false, 0
	end
	local claimable, streak, reward =
		DailyReward.Evaluate(data.Daily, DailyReward.Today(os.time()), Config.Rewards)
	if not claimable or not dataService:AdjustCash(player, reward) then
		return false, 0
	end
	dataService:Set(player, { "Daily" }, { LastClaimDay = DailyReward.Today(os.time()), Streak = streak })
	services.NotificationService:Send(player, `Day {streak} reward: +{reward} coins`, "Reward")
	services.TelemetryService:Economy(
		player,
		"Source",
		reward,
		Enum.AnalyticsEconomyTransactionType.TimedReward,
		`DailyDay{streak}`
	)
	services.TelemetryService:Custom(player, "DailyClaimed", streak)
	local achievements = services.AchievementService
	if achievements and streak >= 7 then
		achievements:Award(player, "Streak7")
	end
	return true, reward
end

function DailyRewardService.Start(_self: any)
	Packets.ClaimDaily.OnServerInvoke = function(player: Player)
		return DailyRewardService:Claim(player)
	end
end

function DailyRewardService.Destroy(_self: any)
	Packets.ClaimDaily.OnServerInvoke = nil
end

return DailyRewardService
