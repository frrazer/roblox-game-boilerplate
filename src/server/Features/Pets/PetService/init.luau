--!strict

-- Pets (docs/features/pets.md): owns PlayerData.Pets. Other server features collect pets through
-- PetService:Grant (rewards, eggs); clients ask to equip or unequip through EquipPet. The equipped team is
-- mirrored as the EquippedPets player attribute (comma-joined ids) so every client can show every player's
-- followers (PetController). Rules are pure in ReplicatedStorage.Features.Pets.Rules.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Features.Pets.Config)
local Signal = require(ReplicatedStorage.Packages.Signal)
local Packets = require(ReplicatedStorage.Features.Pets.Packets)
local Rules = require(ReplicatedStorage.Features.Pets.Rules)

local PetService = {
	Name = "PetService",
	Dependencies = { "DataService" },
	PlayerEquipped = Signal.new() :: Signal.Signal<(Player)>,
}
local services: { [string]: any } = {}

-- The one-time starter grant, recorded with the other one-time grants (PlayerData.Redeemed).
local STARTER_KEY = "Pet_Starter"
local ATTRIBUTE = "EquippedPets"
local MAX_ID = 64

local function publish(player: Player, state: Rules.State)
	player:SetAttribute(ATTRIBUTE, Rules.Encode(state.Equipped))
end

local function save(player: Player, state: Rules.State)
	services.DataService:Set(player, { "Pets" }, state)
	publish(player, state)
end

-- Server-only: collect one pet (reward, egg, quest). Never call it with a client-chosen id unchecked.
-- Returns (ok, reason): "Ok", "NotLoaded", "UnknownPet" or "Full" (inventory capacity reached).
function PetService.Grant(_self: any, player: Player, id: string): (boolean, string)
	local data = services.DataService:GetData(player)
	if not data then
		return false, "NotLoaded"
	end
	local state = Rules.Copy(data.Pets)
	local result = Rules.Grant(state, id, Config)
	if result ~= "Ok" then
		return false, result
	end
	save(player, state)
	return true, result
end

-- Equips (on) or unequips one copy of a pet. Returns (ok, reason) with a Rules.Result reason.
function PetService.Equip(_self: any, player: Player, id: any, on: any): (boolean, string)
	if type(id) ~= "string" or #id > MAX_ID or type(on) ~= "boolean" then
		return false, "Invalid"
	end
	local data = services.DataService:GetData(player)
	if not data then
		return false, "NotLoaded"
	end
	local state = Rules.Copy(data.Pets)
	local result = if on then Rules.Equip(state, id, Config) else Rules.Unequip(state, id)
	if result ~= "Ok" then
		return false, result
	end
	save(player, state)
	if on then
		PetService.PlayerEquipped:Fire(player)
	end
	return true, result
end

-- Studio test commands only (DebugService /reset): no pets owned or equipped. With Redeemed cleared too, the
-- starter pet is granted again on the next join.
function PetService.Reset(_self: any, player: Player)
	if services.DataService:GetData(player) then
		save(player, { Owned = {}, Equipped = {} })
	end
end

-- The equipped ids, in slot order (a copy for other server features; empty before data loads).
function PetService.Equipped(_self: any, player: Player): { string }
	local data = services.DataService:GetData(player)
	return if data then table.clone(data.Pets.Equipped) else {}
end

local function loaded(player: Player, data: any)
	local state = Rules.Clean(data.Pets, Config)
	local saved = data.Pets
	local changed = type(saved) ~= "table"
		or type(saved.Owned) ~= "table"
		or type(saved.Equipped) ~= "table"
		or not Rules.Same(state, saved)
	local starter = Config.StarterPet
	if starter ~= "" and data.Redeemed[STARTER_KEY] ~= true then
		-- Recorded in the same frame as the grant, with no yield in between.
		services.DataService:Set(player, { "Redeemed", STARTER_KEY }, true)
		if Rules.Grant(state, starter, Config) == "Ok" then
			Rules.Equip(state, starter, Config)
		end
		changed = true
	end
	if changed then
		services.DataService:Set(player, { "Pets" }, state)
	end
	publish(player, state)
end

function PetService.Init(_self: any, registry: { [string]: any })
	services = registry
end

function PetService.Start(_self: any)
	Packets.EquipPet.OnServerInvoke = function(player: Player, id: any, on: any)
		return PetService:Equip(player, id, on)
	end
	-- Stays connected: DataService disconnects it after the shutdown release (docs/architecture.md, Player data).
	services.DataService.PlayerLoaded:Connect(loaded)
	for _, player in Players:GetPlayers() do
		local data = services.DataService:GetData(player)
		if data then
			loaded(player, data)
		end
	end
end

function PetService.Destroy(_self: any)
	Packets.EquipPet.OnServerInvoke = nil
	PetService.PlayerEquipped:DisconnectAll()
end

return PetService
