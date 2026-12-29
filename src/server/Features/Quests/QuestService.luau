--!strict

-- Daily quests (Features/Quests/Config, docs/features/daily-and-quests.md). The server clock decides the day; progress and
-- claims live in PlayerData.Quests and reset on the next UTC day. Progress comes from data changes (coins earned,
-- the daily reward claimed) and a minute tick, so no other system has to call in; a game reports its own quest
-- kinds with Progress. The client only asks to claim a quest, by id.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DailyQuests = require(ReplicatedStorage.Features.Quests.Rules)
local Packets = require(ReplicatedStorage.Features.Quests.Packets)
local Quests = require(ReplicatedStorage.Features.Quests.Config)
local Day = require(ReplicatedStorage.Utils.Day)
local Trove = require(ReplicatedStorage.Packages.Trove)

local QuestService = {
	Name = "QuestService",
	Dependencies = { "DataService", "NotificationService", "TelemetryService" },
}
local services: { [string]: any } = {}
-- Each loaded player's last known balance, to turn Cash changes into coins earned.
local balances: { [Player]: number } = {}
-- Set while a quest pays out, so its own coins never count towards "Coins" quests.
local paying: { [Player]: boolean } = {}
local trove = Trove.new()

local function today(): number
	return Day.Today(os.time())
end

-- Writes the deepest paths that changed; a new day replaces the whole table.
local function save(player: Player, before: DailyQuests.State?, after: DailyQuests.State)
	local dataService = services.DataService
	if not before or before.Day ~= after.Day then
		dataService:Set(player, { "Quests" }, after)
		return
	end
	for id, progress in after.Progress do
		if before.Progress[id] ~= progress then
			dataService:Set(player, { "Quests", "Progress", id }, progress)
		end
	end
	for id in after.Claimed do
		if not before.Claimed[id] then
			dataService:Set(player, { "Quests", "Claimed", id }, true)
		end
	end
end

function QuestService.Init(_self: any, registry: { [string]: any })
	services = registry
end

-- Advances every unfinished quest of `kind` today. Never yields.
function QuestService.Progress(_self: any, player: Player, kind: string, amount: number)
	local data = services.DataService:GetData(player)
	if not data then
		return
	end
	local before = data.Quests
	local after, completed = DailyQuests.Advance(before, today(), Quests.Daily, kind, amount)
	if after == before then
		return
	end
	save(player, before, after)
	for _, quest in completed do
		services.TelemetryService:Custom(player, "QuestCompleted", 1, quest.Id)
		services.NotificationService:Send(player, `Quest done: {quest.Title}! Claim it in Rewards.`, "Win")
	end
end

-- Returns (claimed, coins). Pays a completed, unclaimed quest of today once; anything else is refused.
function QuestService.Claim(_self: any, player: Player, id: any): (boolean, number)
	local dataService = services.DataService
	local data = dataService:GetData(player)
	if type(id) ~= "string" or not data then
		return false, 0
	end
	local before = data.Quests
	local after, quest = DailyQuests.Claim(before, today(), Quests.Daily, id)
	if not after or not quest then
		return false, 0
	end
	paying[player] = true
	local paid = dataService:AdjustCash(player, quest.Reward)
	paying[player] = nil
	if not paid then
		return false, 0
	end
	-- Recorded in the same frame as the coins, with no yield in between.
	save(player, before, after)
	services.TelemetryService:Economy(
		player,
		"Source",
		quest.Reward,
		Enum.AnalyticsEconomyTransactionType.TimedReward,
		`DailyQuest_{quest.Id}`
	)
	services.TelemetryService:Custom(player, "QuestClaimed", 1, quest.Id)
	return true, quest.Reward
end

function QuestService.Start(_self: any)
	local dataService = services.DataService
	-- PlayerLoaded/PlayerReleasing stay connected: DataService releases everyone after our Destroy and
	-- disconnects them itself (docs/architecture.md, Player data).
	dataService.PlayerLoaded:Connect(function(player: Player, data: any)
		balances[player] = data.Cash
	end)
	dataService.PlayerReleasing:Connect(function(player: Player)
		balances[player] = nil
		paying[player] = nil
	end)
	trove:Add(dataService.Changed:Connect(function(player: Player, path: { any }, value: any)
		if #path ~= 1 then
			return
		end
		if path[1] == "Cash" and type(value) == "number" then
			local previous = balances[player]
			balances[player] = value
			if previous and value > previous and not paying[player] then
				QuestService:Progress(player, "Coins", value - previous)
			end
		elseif path[1] == "Daily" and type(value) == "table" and value.LastClaimDay == today() then
			-- DailyRewardService records today's claim; /reset writes day 0 and does not count.
			QuestService:Progress(player, "Daily", 1)
		end
	end))
	trove:Add(task.spawn(function()
		while true do
			task.wait(60)
			for player in balances do
				QuestService:Progress(player, "Minutes", 1)
			end
		end
	end))
	Packets.ClaimQuest.OnServerInvoke = function(player: Player, id: string)
		return QuestService:Claim(player, id)
	end
end

function QuestService.Destroy(_self: any)
	Packets.ClaimQuest.OnServerInvoke = nil
	trove:Clean()
	table.clear(balances)
	table.clear(paying)
end

return QuestService
