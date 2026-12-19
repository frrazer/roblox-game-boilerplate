--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Accord = require(ServerScriptService.ServerPackages.Accord)
local ReplicaServer = require(ServerScriptService.ReplicaServer)
local Signal = require(ReplicatedStorage.Packages.Signal)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local DataSessions = require(script.Parent.Parent.Data.DataSessions)

type Path = { string | number }

local DataService = {
	Name = "DataService",
	PlayerLoaded = Signal.new() :: Signal.Signal<(Player, PlayerData.Data)>,
	PlayerReleasing = Signal.new() :: Signal.Signal<(Player, PlayerData.Data)>,
}
local sessions: DataSessions.DataSessions? = nil
local activeStore: Accord.Store? = nil
local token: any = nil
local replicas: { [Player]: ReplicaServer.Replica } = {}
local replicated: { [Player]: { [any]: boolean } } = {}
local connections: { { Disconnect: (self: any) -> () } } = {}
local stopped = false

function DataService.Init(_self: any, _services: { [string]: any })
	token = ReplicaServer.Token("PlayerData")
end

local function createStore(): Accord.Store
	local options = { Template = PlayerData.Template :: any }
	if not RunService:IsStudio() then
		return Accord.New("PlayerData", options)
	end
	local hasAccess = pcall(function()
		DataStoreService:GetDataStore("PlayerData_Studio"):GetAsync("AccessProbe")
	end)
	if hasAccess then
		return Accord.New("PlayerData_Studio", options)
	end
	warn(
		"[DataService] DataStores unavailable; using mock data that resets when Play stops. Enable Studio Access to API Services to test saving."
	)
	return Accord.Mock("PlayerData_Studio", options)
end

local function removeReplica(player: Player)
	local replica = replicas[player]
	replicas[player] = nil
	replicated[player] = nil
	if replica then
		replica:Destroy()
	end
end

local function resync(player: Player, data: PlayerData.Data)
	local replica = replicas[player]
	local keys = replicated[player]
	if not replica or not keys then
		return
	end
	local values = data :: any
	for key in values do
		keys[key] = true
	end
	for key in keys do
		replica:Set({ key }, values[key])
		if values[key] == nil then
			keys[key] = nil
		end
	end
end

local function load(player: Player)
	local activeSessions = sessions
	if stopped or not activeSessions or replicas[player] then
		return
	end
	activeSessions:Load(player)
	local data = activeSessions:GetData(player)
	if not data or replicas[player] then
		return
	end
	local replica = ReplicaServer.New({
		Token = token,
		Tags = { Player = player },
		Data = data :: any,
	})
	replicas[player] = replica
	local keys = {}
	for key in data :: any do
		keys[key] = true
	end
	replicated[player] = keys
	if ReplicaServer.ReadyPlayers[player] then
		replica:Subscribe(player)
	end
	DataService.PlayerLoaded:Fire(player, data)
end

function DataService.GetData(_self: any, player: Player): PlayerData.Data?
	local activeSessions = sessions
	return if activeSessions then activeSessions:GetData(player) else nil
end

function DataService.GetStore(_self: any): Accord.Store?
	return if stopped then nil else activeStore
end

function DataService.GetSession(_self: any, player: Player): Accord.ProfileSession?
	local activeSessions = sessions
	return if activeSessions then activeSessions:GetSession(player) else nil
end

function DataService.GetReplica(_self: any, player: Player): ReplicaServer.Replica?
	return if DataService:GetData(player) then replicas[player] else nil
end

function DataService.Set(_self: any, player: Player, path: Path, value: any): boolean
	local replica = DataService:GetReplica(player)
	if not replica then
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
	return true
end

function DataService.Start(_self: any)
	table.insert(
		connections,
		ReplicaServer.NewReadyPlayer:Connect(function(player: Player)
			local replica = replicas[player]
			if replica then
				replica:Subscribe(player)
			end
		end)
	)
	task.spawn(function()
		local store = createStore()
		activeStore = store
		sessions = DataSessions.new(store, {
			IsPresent = function(player)
				return player.Parent == Players
			end,
			Releasing = function(player, data)
				DataService.PlayerReleasing:Fire(player, data)
			end,
			Refreshed = resync,
			Ended = removeReplica,
		})
		if stopped then
			(sessions :: DataSessions.DataSessions):Destroy()
			return
		end
		table.insert(connections, Players.PlayerAdded:Connect(load))
		for _, player in Players:GetPlayers() do
			task.defer(load, player)
		end
	end)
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
	if not DataService:Set(player, { "Cash" }, nextBalance) then
		return false
	end
	return DataService:RequestSave(player)
end

function DataService.Destroy(_self: any)
	stopped = true
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	local activeSessions = sessions
	if activeSessions then
		activeSessions:Destroy()
	end
end

return DataService
