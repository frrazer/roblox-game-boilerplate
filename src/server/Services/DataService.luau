--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProfileStore = require(ServerScriptService.ServerPackages.ProfileStore)
local ReplicaServer = require(ServerScriptService.ReplicaServer)
local Signal = require(ReplicatedStorage.Packages.Signal)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local DataSessions = require(script.Parent.Parent.Data.DataSessions)
local GuardedProfileStore = require(script.Parent.Parent.Data.GuardedProfileStore)

type Path = { string | number }

local DataService = {
	Name = "DataService",
	Dependencies = {},
	PlayerLoaded = Signal.new() :: Signal.Signal<(Player, PlayerData.Data)>,
	PlayerReleasing = Signal.new() :: Signal.Signal<(Player, PlayerData.Data)>,
	-- Fires after every change made through Set or AdjustCash.
	Changed = Signal.new() :: Signal.Signal<(Player, Path, any)>,
}
local sessions: DataSessions.DataSessions? = nil
local token: any = nil
local replicas: { [Player]: ReplicaServer.Replica } = {}
-- Whom PlayerLoaded fired for, until PlayerReleasing does: once each, even when the session ended first.
local loaded: { [Player]: PlayerData.Data } = {}
local connections: { { Disconnect: (self: any) -> () } } = {}
local warnedMock = false

function DataService.Init(_self: any, _services: { [string]: any })
	local storeName = if RunService:IsStudio() then "PlayerData_Studio" else "PlayerData"
	local store = GuardedProfileStore(ProfileStore.New(storeName, PlayerData.Template :: any), function()
		return ProfileStore.DataStoreState
	end)
	sessions = DataSessions.new(store, function(player)
		return player.Parent == Players
	end)
	token = ReplicaServer.Token("PlayerData")
end

local function removeReplica(player: Player)
	local replica = replicas[player]
	replicas[player] = nil
	if replica then
		replica:Destroy()
	end
end

local function announceRelease(player: Player)
	local data = loaded[player]
	loaded[player] = nil
	if data then
		DataService.PlayerReleasing:Fire(player, data)
	end
end

local function load(player: Player)
	local activeSessions = sessions
	if not activeSessions then
		return
	end
	activeSessions:Load(player)
	local data = activeSessions:GetData(player)
	if not data then
		return
	end
	if ProfileStore.DataStoreState ~= "Access" and not warnedMock then
		warnedMock = true
		warn(
			`[DataService] DataStores unavailable ({ProfileStore.DataStoreState}); using mock data that resets when Play stops. Enable Studio Access to API Services to test saving.`
		)
	end
	local replica = ReplicaServer.New({
		Token = token,
		Tags = { Player = player },
		Data = PlayerData.PublicView(data) :: any,
	})
	replicas[player] = replica
	if ReplicaServer.ReadyPlayers[player] then
		replica:Subscribe(player)
	end
	loaded[player] = data
	DataService.PlayerLoaded:Fire(player, data)
end

function DataService.GetData(_self: any, player: Player): PlayerData.Data?
	local activeSessions = sessions
	return if activeSessions then activeSessions:GetData(player) else nil
end

-- The only way to change replicated data. Refuses private keys (PlayerData.Private); a key missing from
-- PlayerData.Template is a typo and errors, instead of being saved under the wrong name.
function DataService.Set(_self: any, player: Player, path: Path, value: any): boolean
	local data = DataService:GetData(player)
	local replica = replicas[player]
	local key = path[1]
	if type(key) == "string" and (PlayerData.Template :: any)[key] == nil then
		error(`[DataService] "{key}" is not a PlayerData.Template key`, 2)
	end
	if not data or not replica or type(key) ~= "string" or PlayerData.Private[key] then
		return false
	end
	if type(value) ~= "table" then
		local parent: any = replica.Data
		for index = 1, #path - 1 do
			parent = if type(parent) == "table" then parent[path[index]] else nil
		end
		if type(parent) == "table" and parent[path[#path]] == value then
			return true
		end
	end
	replica:Set(path :: any, value)
	-- Keep the profile pointing at the same top-level value as the replica, so it is saved.
	local profileData: any = data
	profileData[key] = (replica.Data :: any)[key]
	DataService.Changed:Fire(player, path, value)
	return true
end

function DataService.Start(_self: any)
	table.insert(connections, Players.PlayerAdded:Connect(load))
	table.insert(
		connections,
		Players.PlayerRemoving:Connect(function(player)
			local activeSessions = sessions
			if not activeSessions then
				return
			end
			announceRelease(player)
			activeSessions:Release(player)
			removeReplica(player)
		end)
	)
	table.insert(
		connections,
		ReplicaServer.NewReadyPlayer:Connect(function(player: Player)
			local replica = replicas[player]
			if replica then
				replica:Subscribe(player)
			end
		end)
	)
	for _, player in Players:GetPlayers() do
		task.defer(load, player)
	end
end

function DataService.RequestSave(_self: any, player: Player): boolean
	local activeSessions = sessions
	return if activeSessions then activeSessions:RequestSave(player) else false
end

function DataService.WaitForSave(_self: any, player: Player, saved: (any) -> boolean): boolean
	local activeSessions = sessions
	return if activeSessions then activeSessions:WaitForSave(player, saved) else false
end

function DataService.AdjustCash(_self: any, player: Player, amount: number): boolean
	if amount ~= amount or math.abs(amount) == math.huge or amount % 1 ~= 0 then
		return false
	end
	local data = DataService:GetData(player)
	if not data then
		return false
	end
	local nextBalance = data.Cash + amount
	if nextBalance < 0 or nextBalance > 9007199254740991 then
		return false
	end
	-- Autosave persists this; forcing a save per adjustment would exhaust the DataStore budget.
	return DataService:Set(player, { "Cash" }, nextBalance)
end

function DataService.Destroy(_self: any)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	local activeSessions = sessions
	if activeSessions then
		for player in table.clone(loaded) do
			announceRelease(player)
		end
		activeSessions:Destroy()
	end
	for player in replicas do
		removeReplica(player)
	end
	-- Released last, so other services connect PlayerLoaded/PlayerReleasing without cleaning them up.
	DataService.PlayerLoaded:DisconnectAll()
	DataService.PlayerReleasing:DisconnectAll()
	DataService.Changed:DisconnectAll()
end

return DataService
