--!strict

-- Equips one owned shop item at a time and applies its Effect to the character.
-- The equipped id is saved (PlayerData.Equipped) and mirrored as the Equipped player attribute.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Packets = require(ReplicatedStorage.Features.Inventory.Packets)
local ShopCatalog = require(ReplicatedStorage.Features.Inventory.Catalog)
local Trove = require(ReplicatedStorage.Packages.Trove)
local Equipping = require(script.Equipping)

local InventoryService = { Name = "InventoryService", Dependencies = { "DataService" } }
local services: { [string]: any } = {}
-- One trove per loaded player, so CharacterAdded connections leave with the player.
local playerTroves: { [Player]: any } = {}

local function apply(player: Player)
	local data = services.DataService:GetData(player)
	local item = if data then ShopCatalog.ById[data.Equipped] else nil
	player:SetAttribute("Equipped", if item then item.Id else nil)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local effect = item and item.Effect
		humanoid.WalkSpeed = if effect and effect.WalkSpeed
			then effect.WalkSpeed
			else StarterPlayer.CharacterWalkSpeed
	end
end

local function equip(player: Player, itemId: any): (boolean, string)
	local dataService = services.DataService
	local data = dataService:GetData(player)
	if not data then
		return false, "NotLoaded"
	end
	local result = Equipping.Check(data, ShopCatalog.ById, itemId)
	if result ~= "Ok" then
		return false, result
	end
	dataService:Set(player, { "Equipped" }, itemId)
	apply(player)
	return true, "Ok"
end

function InventoryService.Init(_self: any, registry: { [string]: any })
	services = registry
end

function InventoryService.Start(_self: any)
	Packets.Equip.OnServerInvoke = equip
	local function watch(player: Player)
		local own = Trove.new()
		playerTroves[player] = own
		-- The Humanoid may not exist yet when CharacterAdded fires. One wait per player at a time:
		-- adding a thread per respawn to the trove would grow it all session.
		local pending: thread? = nil
		own:Add(function()
			if pending then
				task.cancel(pending)
			end
		end)
		own:Connect(player.CharacterAdded, function(character: Model)
			if pending then
				task.cancel(pending)
			end
			pending = task.spawn(function()
				if character:WaitForChild("Humanoid", 5) then
					apply(player)
				end
				pending = nil
			end)
		end)
		apply(player)
	end
	-- PlayerLoaded/PlayerReleasing stay connected: DataService releases everyone after our Destroy and
	-- disconnects them itself (docs/architecture.md, Player data).
	services.DataService.PlayerLoaded:Connect(watch)
	services.DataService.PlayerReleasing:Connect(function(player: Player)
		local own = playerTroves[player]
		playerTroves[player] = nil
		if own then
			own:Destroy()
		end
	end)
	for _, player in Players:GetPlayers() do
		if services.DataService:GetData(player) then
			watch(player)
		end
	end
end

function InventoryService.Destroy(_self: any)
	Packets.Equip.OnServerInvoke = nil
	for _, own in playerTroves do
		own:Destroy()
	end
	table.clear(playerTroves)
end

return InventoryService
