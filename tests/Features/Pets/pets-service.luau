--!strict
-- PetService loaded for real through the harness: the starter pet once, the grant API other features call,
-- equip requests from the client validated on the server, the EquippedPets attribute every client follows, and
-- the saved Pets table surviving a rejoin (validated by PlayerData).
local H = require("../../lib/harness")
local PlayerData = require("../../lib/player-data")
local Rules = require("../../../src/shared/Features/Pets/Rules")

local config = {
	Capacity = 3,
	EquipSlots = 2,
	StarterPet = "Dog",
	Pets = {
		Cat = { Name = "Cat", Order = 2, Model = "Cat" },
		Dog = { Name = "Dog", Order = 1, Model = "Dog" },
	},
}

local function newData(): { [string]: any }
	return { Pets = { Owned = {}, Equipped = {} }, Redeemed = {} }
end

local function setup(data: { [string]: any }, starter: string?)
	local equipPet: { [string]: any } = {}
	local shipped = table.clone(config) :: any
	shipped.StarterPet = starter or config.StarterPet
	local service = H.load("src/server/Features/Pets/PetService/init.luau", {
		ReplicatedStorage = {
			Features = { Pets = { Config = shipped, Rules = Rules, Packets = { EquipPet = equipPet } } },
			Packages = { Signal = { new = H.signal } },
		},
	})
	local dataService = H.dataService(data)
	service:Init({ DataService = dataService })
	service:Start()
	return service, dataService, equipPet
end

-- First join: the starter pet is granted and equipped once, recorded in Redeemed in the same write frame.
local saved = newData()
local player = H.player()
do
	local service, dataService = setup(saved)
	service.PlayerEquipped:Connect(function()
		error("starter auto-equip counted as a player action")
	end)
	dataService.PlayerLoaded:Fire(player, saved)
	assert(saved.Pets.Owned.Dog == 1 and saved.Pets.Equipped[1] == "Dog", "starter pet granted and equipped")
	assert(saved.Redeemed.Pet_Starter == true)
	assert(player:GetAttribute("EquippedPets") == "Dog", "the attribute other clients read")
	dataService.PlayerLoaded:Fire(player, saved)
	assert(saved.Pets.Owned.Dog == 1, "the starter pet is granted only once")
end

-- Grant API, capacity, equip/unequip requests, slot limit, duplicate copies and refused client input.
do
	local service, _, equipPet = setup(saved)
	local ok, reason = service:Grant(player, "Cat")
	assert(ok and reason == "Ok" and saved.Pets.Owned.Cat == 1)
	assert(select(2, service:Grant(player, "Nope")) == "UnknownPet")
	assert(service:Grant(player, "Dog") and saved.Pets.Owned.Dog == 2, "a duplicate copy stacks")
	ok, reason = service:Grant(player, "Cat")
	assert(not ok and reason == "Full" and saved.Pets.Owned.Cat == 1, "capacity full refuses")

	local request = equipPet.OnServerInvoke
	assert(type(request) == "function", "EquipPet bound in Start")
	ok, reason = request(player, "Cat", true)
	assert(ok and reason == "Ok" and player:GetAttribute("EquippedPets") == "Dog,Cat")
	ok, reason = request(player, "Dog", true)
	assert(not ok and reason == "SlotsFull", "the slot limit holds")
	ok, reason = request(player, "Cat", false)
	assert(ok and player:GetAttribute("EquippedPets") == "Dog")
	ok = request(player, "Dog", true)
	assert(ok and player:GetAttribute("EquippedPets") == "Dog,Dog", "two copies of one pet equip")
	for _, bad in { { 5, true }, { "Dog", "yes" }, { nil, true }, { string.rep("a", 200), true } } do
		ok, reason = request(player, bad[1], bad[2])
		assert(not ok and reason == "Invalid", "malformed requests are refused")
	end
	ok, reason = request(player, "Cat", false)
	assert(not ok and reason == "NotEquipped")
	assert(PlayerData.Validate(saved), "the saved Pets table is valid player data")
end

-- Rejoin: a fresh service over the same saved data restores the team; a broken save is cleaned, not rejected.
do
	local rejoined = H.player(2)
	local _, dataService = setup(saved)
	dataService.PlayerLoaded:Fire(rejoined, saved)
	assert(rejoined:GetAttribute("EquippedPets") == "Dog,Dog" and saved.Pets.Owned.Cat == 1)

	local broken = newData()
	broken.Redeemed.Pet_Starter = true
	broken.Pets = { Owned = { Cat = 1, Retired = 2 }, Equipped = { "Retired", "Cat", "Cat" } }
	local _, brokenService = setup(broken)
	brokenService.PlayerLoaded:Fire(H.player(3), broken)
	assert(
		#broken.Pets.Equipped == 1 and broken.Pets.Equipped[1] == "Cat",
		"invalid equipped entries dropped"
	)
	assert(broken.Pets.Owned.Retired == 2, "a pet removed from the config is kept in the save")
end

-- No starter when it is off; nothing before data loads.
do
	local data = newData()
	local service, dataService = setup(data, "")
	dataService.PlayerLoaded:Fire(H.player(4), data)
	assert(next(data.Pets.Owned) == nil and data.Redeemed.Pet_Starter == nil)
	dataService.Loaded = false
	local ok, reason = service:Grant(H.player(4), "Cat")
	assert(not ok and reason == "NotLoaded")
end

-- PlayerData: the template carries Pets and validation refuses malformed saves.
do
	assert(type(PlayerData.Template.Pets) == "table" and #PlayerData.Template.Pets.Equipped == 0)
	assert(PlayerData.Validate({ Pets = { Owned = { Cat = 2 }, Equipped = { "Cat" } } }))
	assert(not PlayerData.Validate({ Pets = "x" }))
	assert(not PlayerData.Validate({ Pets = { Owned = { Cat = 1.5 }, Equipped = {} } }))
	assert(not PlayerData.Validate({ Pets = { Owned = {}, Equipped = { 3 } } }))
end

print("PASS pet service: starter once, grant API, capacity, equip requests, slot limit, duplicates, rejoin")
return true
