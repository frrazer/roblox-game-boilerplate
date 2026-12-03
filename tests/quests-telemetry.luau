--!strict
-- The daily and quest reports TelemetryService adds (docs/features/daily-and-quests.md): what reaches
-- AnalyticsService on a live server and what Studio prints instead.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local H = require("./lib/harness")
local trove = H.trove()

local function signal()
	return {
		Connect = function()
			return { Disconnect = function() end }
		end,
		Fire = function() end,
	}
end

local function load(studio: boolean)
	local calls, printed = {}, {}
	local analytics = setmetatable({}, {
		__index = function(_self, method)
			return function(_analytics, ...)
				table.insert(calls, { method, ... })
			end
		end,
	})
	local engine = {
		AnalyticsService = analytics,
		HttpService = {},
		RunService = {
			IsStudio = function()
				return studio
			end,
		},
		ReplicatedStorage = { Packages = { Trove = trove } },
		Players = {
			PlayerAdded = signal(),
			PlayerRemoving = signal(),
			GetPlayers = function()
				return {}
			end,
		},
	}
	local service = luau.load(fs.readFile("src/server/Services/TelemetryService.luau"), {
		environment = {
			game = {
				GetService = function(_self, name)
					return engine[name]
				end,
			},
			require = function(module)
				return if module == trove
					then trove
					else {
						ShopOpened = { OnServerEvent = signal() },
						ScreenOpened = { OnServerEvent = signal() },
					}
			end,
			Enum = {
				AnalyticsCustomFieldKeys = { CustomField01 = { Name = "CustomField01" } },
			},
			print = function(text)
				table.insert(printed, text)
			end,
		},
	})()
	service:Init({ DataService = { PlayerLoaded = signal(), PlayerReleasing = signal() } })
	service:Start()
	return service, calls, printed
end

local player = {}

do
	local service, calls, printed = load(false)
	service:DailyClaimed(player, 3)
	service:QuestCompleted(player, "Coins")
	service:QuestClaimed(player, "Coins")
	assert(#printed == 0 and #calls == 3)
	assert(calls[1][1] == "LogCustomEvent" and calls[1][3] == "DailyClaimed" and calls[1][4] == 3)
	assert(calls[2][3] == "QuestCompleted" and calls[2][4] == 1 and calls[2][5].CustomField01 == "Coins")
	assert(calls[3][3] == "QuestClaimed" and calls[3][5].CustomField01 == "Coins")
end

do
	local service, calls, printed = load(true)
	service:DailyClaimed(player, 3)
	service:QuestCompleted(player, "Coins")
	service:QuestClaimed(player, "Play")
	assert(#calls == 0)
	assert(printed[1] == "[Analytics] daily claimed 3", printed[1])
	assert(printed[2] == "[Analytics] quest completed Coins", printed[2])
	assert(printed[3] == "[Analytics] quest claimed Play", printed[3])
end

print("PASS quest telemetry: daily claims, quest completions and quest claims reported, printed in Studio")
return true
