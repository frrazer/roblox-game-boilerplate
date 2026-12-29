--!strict
-- Settings persist across a rejoin, headlessly: the real SettingsService takes SetSetting packets, the real
-- DataSessions and PlayerData hold the profile, and a fake ProfileStore keeps each save as JSON (what a DataStore
-- round trip keeps). Leave, start a new server on the same store, join again: the same values come back.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local H = require("../../lib/harness")
local PlayerData = require("../../lib/player-data")

local function signal()
	local callbacks = {}
	return {
		Connect = function(_self, callback)
			table.insert(callbacks, callback)
		end,
		Fire = function()
			for _, callback in callbacks do
				callback()
			end
		end,
	}
end

-- ProfileStore's Reconcile: missing keys, nested ones included, come from the template.
local function reconcile(target: { [string]: any }, template: { [string]: any })
	for key, value in template do
		if target[key] == nil then
			target[key] = if type(value) == "table" then table.clone(value) else value
		elseif type(value) == "table" and type(target[key]) == "table" then
			reconcile(target[key], value)
		end
	end
end

-- A DataStore-backed profile store: one JSON document per key, written on Save and on EndSession.
local function store()
	local saved: { [string]: string } = {}
	local self = { Saved = saved }
	function self.StartSessionAsync(_self, key: string)
		local p: any = {
			Data = if saved[key] then serde.decode("json", saved[key]) else {},
			LastSavedData = {},
			active = true,
		}
		p.OnSave = signal()
		p.OnSessionEnd = signal()
		function p.IsActive(profile)
			return profile.active
		end
		function p.AddUserId() end
		function p.Reconcile(profile)
			reconcile(profile.Data, PlayerData.Template)
		end
		function p.Save(profile)
			profile.OnSave:Fire()
			saved[key] = serde.encode("json", profile.Data)
			profile.LastSavedData = serde.decode("json", saved[key])
		end
		function p.EndSession(profile)
			if profile.active then
				profile:Save()
			end
			profile.active = false
		end
		return p
	end
	return self
end

local DataSessions = luau.load(fs.readFile("src/server/Data/DataSessions.luau"), {
	environment = {
		script = { Parent = { PlayerData = PlayerData } },
		require = function(value)
			return value
		end,
		warn = function() end,
		os = os,
		task = { wait = function() end },
	},
})()

-- One server: a session store over the shared profile store and SettingsService listening to SetSetting.
local function server(profiles)
	local sessions = DataSessions.new(profiles, function()
		return true
	end)
	local packet = { OnServerEvent = H.signal() }
	local service = H.load("src/server/Features/Settings/SettingsService.luau", {
		ServerScriptService = { Data = { PlayerData = PlayerData } },
		ReplicatedStorage = { Features = { Settings = { Packets = { SetSetting = packet } } } },
	})
	local writes = {}
	local dataService = {
		GetData = function(_self, player)
			return sessions:GetData(player)
		end,
		Set = function(_self, player, path, value)
			local data = sessions:GetData(player)
			if not data then
				return false
			end
			local parent: any = data
			for index = 1, #path - 1 do
				parent = parent[path[index]]
			end
			parent[path[#path]] = value
			table.insert(writes, { Path = table.clone(path), Value = value })
			return true
		end,
	}
	service:Init({ DataService = dataService })
	service:Start()
	return {
		Sessions = sessions,
		Service = service,
		Writes = writes,
		-- What a client's SetSetting packet does once Packet's server-side limiter lets it through.
		Send = function(player, name: any, value: any)
			packet.OnServerEvent:Fire(player, name, value)
		end,
		Stop = function()
			service:Destroy()
			sessions:Destroy()
		end,
	}
end

local function settingsOf(data: any): { [string]: number }
	return table.clone(data.Settings)
end

local profiles = store()
local player = H.player(7)

-- First join: the template's defaults.
local first = server(profiles)
first.Sessions:Load(player)
local data = assert(first.Sessions:GetData(player), "first join loads")
for key, value in PlayerData.Template.Settings do
	assert(data.Settings[key] == value, `default {key}`)
end

-- The client changes every kind of setting; the server cleans each value before storing it.
first.Send(player, "MusicVolume", 0.3)
first.Send(player, "SfxVolume", 0)
first.Send(player, "LowGraphics", 1)
first.Send(player, "ReduceMotion", 0.9)
assert(data.Settings.MusicVolume == 0.3 and data.Settings.SfxVolume == 0, "volumes stored")
assert(data.Settings.LowGraphics == 1 and data.Settings.ReduceMotion == 1, "toggles stored as 0 or 1")

-- Nothing a client sends outside the rules reaches the profile.
local before = settingsOf(data)
local writes = #first.Writes
for _, bad in
	{
		{ "Cash", 999 },
		{ "Unknown", 1 },
		{ 42, 1 },
		{ "MusicVolume", "loud" },
		{ "MusicVolume", 0 / 0 },
		{ nil, nil },
	}
do
	first.Send(player, bad[1], bad[2])
end
assert(#first.Writes == writes, "rejected settings are never written")
assert(data.Cash == 0, "SetSetting never touches another key")
for key, value in before do
	assert(data.Settings[key] == value, `rejected writes leave {key} alone`)
end
assert(first.Service:Set(player, "MusicVolume", 7) and data.Settings.MusicVolume == 1, "volumes clamp to 1")
assert(first.Service:Set(player, "MusicVolume", 0.3) and data.Settings.MusicVolume == 0.3)
assert(not first.Service:Set(player, "Nope", 1), "Set reports a refusal")
assert(not first.Service:Set(H.player(8), "MusicVolume", 0.2), "no write before that player's data loads")

-- Leave (the session ends and saves), then a new server on the same store: the player rejoins.
local expected = settingsOf(data)
first.Sessions:Release(player)
first.Stop()
local savedJson = assert(profiles.Saved["Player_7"], "the session saved on leave")
assert(PlayerData.Validate(serde.decode("json", savedJson)), "the saved document validates on the next load")

local second = server(profiles)
second.Sessions:Load(player)
local rejoined = assert(second.Sessions:GetData(player), "rejoin loads the saved profile")
for key, value in expected do
	assert(rejoined.Settings[key] == value, `{key} survives the rejoin ({rejoined.Settings[key]} ~= {value})`)
end
assert(rejoined.Settings.MusicVolume == 0.3 and rejoined.Settings.LowGraphics == 1)

-- An old save without a newer setting key still loads, with that key at its default.
local legacy = store()
legacy.Saved["Player_9"] = serde.encode("json", { Settings = { MusicVolume = 0.1 } })
local third = server(legacy)
local old = H.player(9)
third.Sessions:Load(old)
local oldData = assert(third.Sessions:GetData(old), "an old save loads")
assert(
	oldData.Settings.MusicVolume == 0.1
		and oldData.Settings.LowGraphics == PlayerData.Template.Settings.LowGraphics
)
second.Stop()
third.Stop()

-- Writes are rate-limited on the server: Packet drops SetSetting fires over its limit before the handler runs.
local packets = fs.readFile("src/shared/Features/Settings/Packets.luau")
assert(
	string.find(
		packets,
		'SetSetting = Packet%("SetSetting", Packet%.String, Packet%.NumberF32%):RateLimit%(%d+, %d+%)'
	),
	"SetSetting keeps its server-side RateLimit"
)

print(
	"PASS settings: cleaned writes, rejected writes, persisted across a rejoin, old saves reconciled, rate-limited"
)
return true
