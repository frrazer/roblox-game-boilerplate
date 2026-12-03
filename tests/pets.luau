--!strict
-- Pet rules (src/shared/Pets/Rules.luau) and follow geometry (Follow.luau) headless: collect up to the
-- inventory capacity, equip up to the equip slots, unequip, several copies of one pet, saved-state cleaning,
-- the attribute other clients read, the inventory list, and the shipped config.
local Rules = require("../src/shared/Pets/Rules")
local Follow = require("../src/shared/Pets/Follow")
local Config = require("../src/shared/Pets/Config")

local config = {
	Capacity = 3,
	EquipSlots = 2,
	Pets = {
		Cat = { Name = "Cat", Order = 2, Model = "Cat" },
		Dog = { Name = "Dog", Order = 1, Model = "Dog" },
	},
}

-- Collect: known pets only, one copy per grant, refused once the inventory is full.
do
	local state = Rules.New()
	assert(Rules.Grant(state, "Cat", config) == "Ok" and state.Owned.Cat == 1)
	assert(Rules.Grant(state, "Nope", config) == "UnknownPet")
	assert(Rules.Grant(state, 7, config) == "UnknownPet")
	assert(Rules.Grant(state, "__index", config) == "UnknownPet")
	assert(Rules.Grant(state, "Cat", config) == "Ok" and state.Owned.Cat == 2, "a second copy stacks")
	assert(Rules.Grant(state, "Dog", config) == "Ok" and Rules.Count(state) == 3)
	assert(Rules.Grant(state, "Dog", config) == "Full", "capacity full refuses the grant")
	assert(Rules.Count(state) == 3 and state.Owned.Dog == 1, "a refused grant changes nothing")
end

-- Equip, slot limit, unequip.
do
	local state = Rules.New()
	assert(Rules.Equip(state, "Cat", config) == "NotOwned")
	assert(Rules.Equip(state, "Nope", config) == "UnknownPet")
	Rules.Grant(state, "Cat", config)
	Rules.Grant(state, "Dog", config)
	Rules.Grant(state, "Dog", config)
	assert(Rules.Equip(state, "Cat", config) == "Ok" and #state.Equipped == 1)
	assert(Rules.Equip(state, "Cat", config) == "AllEquipped", "one owned Cat equips once")
	assert(Rules.Equip(state, "Dog", config) == "Ok" and #state.Equipped == 2)
	assert(Rules.Equip(state, "Dog", config) == "SlotsFull", "the slot limit refuses a third pet")
	assert(Rules.Unequip(state, "Cat") == "Ok" and #state.Equipped == 1 and state.Equipped[1] == "Dog")
	assert(Rules.Unequip(state, "Cat") == "NotEquipped")
	assert(Rules.Unequip(state, 3) == "NotEquipped")
	-- Duplicate ids: two owned Dogs fill both slots; unequipping removes one copy.
	assert(Rules.Equip(state, "Dog", config) == "Ok")
	assert(state.Equipped[1] == "Dog" and state.Equipped[2] == "Dog")
	assert(Rules.EquippedCount(state, "Dog") == 2)
	assert(Rules.Unequip(state, "Dog") == "Ok" and Rules.EquippedCount(state, "Dog") == 1)
	assert(state.Owned.Dog == 2, "unequip never removes the pet")
end

-- Saved state: copies are independent; cleaning keeps unknown owned ids (a pet removed from the config is not
-- lost) but drops equipped entries that are unknown, not owned, over-equipped or over the slots.
do
	local state = Rules.New()
	Rules.Grant(state, "Cat", config)
	local copy = Rules.Copy(state)
	copy.Owned.Cat = 5
	table.insert(copy.Equipped, "Cat")
	assert(state.Owned.Cat == 1 and #state.Equipped == 0)

	local cleaned = Rules.Clean({
		Owned = { Cat = 1, Dog = 2, Retired = 1, Bad = -1, Half = 0.5, [4] = 1 },
		Equipped = { "Retired", "Cat", "Cat", "Dog", "Dog", "Dog", 9 },
	}, config)
	assert(cleaned.Owned.Cat == 1 and cleaned.Owned.Dog == 2 and cleaned.Owned.Retired == 1)
	assert(cleaned.Owned.Bad == nil and cleaned.Owned.Half == nil and cleaned.Owned[4 :: any] == nil)
	assert(#cleaned.Equipped == 2 and cleaned.Equipped[1] == "Cat" and cleaned.Equipped[2] == "Dog")
	local empty = Rules.Clean(nil, config)
	assert(next(empty.Owned) == nil and #empty.Equipped == 0)
	assert(#Rules.Clean({ Owned = "x", Equipped = "y" }, config).Equipped == 0)
	assert(Rules.Same(cleaned, Rules.Copy(cleaned)) and not Rules.Same(cleaned, empty))
end

-- The EquippedPets attribute: comma-joined ids, decoded to known ids within the slots.
do
	assert(Rules.Encode({ "Cat", "Dog" }) == "Cat,Dog" and Rules.Encode({}) == "")
	local decoded = Rules.Decode("Cat,Nope,Dog,Dog", config)
	assert(#decoded == 2 and decoded[1] == "Cat" and decoded[2] == "Dog")
	assert(#Rules.Decode(nil, config) == 0 and #Rules.Decode("", config) == 0)
end

-- The inventory list: one entry per owned copy, ordered by the pet's Order, equipped copies first.
do
	local state = Rules.New()
	Rules.Grant(state, "Cat", config)
	Rules.Grant(state, "Cat", config)
	Rules.Grant(state, "Dog", config)
	Rules.Equip(state, "Cat", config)
	state.Owned.Retired = 1
	local entries = Rules.Entries(state, config)
	assert(#entries == 3, "unknown pets are not listed")
	assert(entries[1].Id == "Dog" and not entries[1].Equipped)
	assert(entries[2].Id == "Cat" and entries[2].Copy == 1 and entries[2].Equipped)
	assert(entries[3].Id == "Cat" and entries[3].Copy == 2 and not entries[3].Equipped)
	assert(entries[2].Name == "Cat")
end

-- Follow: slots sit behind the player, spread side to side, rows wrap; smoothing and bob stay in range.
do
	local follow = Config.Follow
	local x1, z1 = Follow.Slot(1, 1, follow)
	assert(x1 == 0 and z1 > 0, "a single pet sits straight behind")
	local xa, za = Follow.Slot(1, 2, follow)
	local xb, zb = Follow.Slot(2, 2, follow)
	assert(math.abs(xa + xb) < 1e-9 and xa < xb and za == zb, "two pets flank the line behind")
	local _, zRow2 = Follow.Slot(follow.PerRow + 1, follow.PerRow + 1, follow)
	assert(zRow2 > z1, "a full row wraps further back")
	for _, dt in { 0, 1 / 240, 1 / 60, 1, 100 } do
		local alpha = Follow.Alpha(dt, follow.Smoothing)
		assert(alpha >= 0 and alpha <= 1)
	end
	assert(Follow.Alpha(1 / 60, follow.Smoothing) > 0)
	local low, high = math.huge, -math.huge
	for step = 0, 200 do
		local bob = Follow.Bob(step / 50, 1, follow)
		low, high = math.min(low, bob), math.max(high, bob)
	end
	assert(high <= follow.Bob + 1e-9 and low >= -follow.Bob - 1e-9 and high - low > follow.Bob)
	assert(Follow.Bob(0.3, 1, follow) ~= Follow.Bob(0.3, 2, follow), "pets bob out of step")
	assert(Follow.Snap(follow.Teleport + 1, follow) and not Follow.Snap(follow.Teleport - 1, follow))
end

-- The shipped config: every pet has a name, an order and a model with a placeholder; the starter pet exists.
do
	assert(Config.Capacity >= Config.EquipSlots and Config.EquipSlots >= 1)
	assert(Config.StarterPet == "" or Config.Pets[Config.StarterPet], "StarterPet is a configured pet")
	for id, pet in Config.Pets do
		assert(type(pet.Name) == "string" and #pet.Name > 0 and type(pet.Order) == "number", id)
		assert(Config.Placeholders[pet.Model], `{id} has no placeholder model {pet.Model}`)
		assert(not string.find(id, ",", 1, true), `{id}: pet ids cannot contain commas`)
	end
	for name, model in Config.Placeholders do
		assert(model.Shape == "Ball" or model.Shape == "Block", name)
		assert(#model.Body == 3 and model.Size > 0, name)
	end
end

print(
	"PASS pets: collect, capacity full, equip, slot limit, unequip, duplicate ids, clean, attribute, list, follow"
)
return true
