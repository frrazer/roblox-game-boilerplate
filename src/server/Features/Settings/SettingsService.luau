--!strict

local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packets = require(ReplicatedStorage.Features.Settings.Packets)
local PlayerData = require(ServerScriptService.Data.PlayerData)

-- Stores per-player preferences sent by the Settings screen in PlayerData.Settings (saved with the profile).
-- SetSetting is rate-limited by Packet before it reaches the handler; every value is cleaned here.
local SettingsService = { Name = "SettingsService", Dependencies = { "DataService" } }
local services: { [string]: any } = {}
local connection: { Disconnect: (self: any) -> () }? = nil

-- Stores one setting after PlayerData.CleanSetting; false when the name or value is refused or no data is loaded.
function SettingsService.Set(_self: any, player: Player, name: any, value: any): boolean
	local clean = PlayerData.CleanSetting(name, value)
	if clean == nil or not services.DataService:GetData(player) then
		return false
	end
	return services.DataService:Set(player, { "Settings", name }, clean)
end

function SettingsService.Init(_self: any, registry: { [string]: any })
	services = registry
end

function SettingsService.Start(_self: any)
	connection = Packets.SetSetting.OnServerEvent:Connect(function(player: Player, name: any, value: any)
		SettingsService:Set(player, name, value)
	end) :: any
end

function SettingsService.Destroy(_self: any)
	if connection then
		connection:Disconnect()
		connection = nil
	end
end

return SettingsService
