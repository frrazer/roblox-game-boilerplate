--!strict

-- Pets (docs/features/pets.md): the roster, the inventory capacity and equip slots, the starter pet and how
-- followers move. Pure data, read by PetService, PetController, Screens/Inventory and tests/pets.luau.
--
-- Models are data-driven: a pet's `Model` names a Model in ReplicatedStorage[ModelFolder] (rigged CC0 bases,
-- ticket 20); when that folder or model is missing the client builds `Placeholders[Model]` from primitives.
export type Pet = { Name: string, Order: number, Model: string }
export type Placeholder = {
	Shape: "Ball" | "Block",
	Size: number, -- body size in studs
	Body: { number }, -- RGB 0-255
	Ears: boolean,
}
export type Follow = {
	Distance: number, -- studs behind the player's root to the first row
	Spacing: number, -- studs between pets in a row, and between rows
	PerRow: number,
	Height: number, -- studs from the player's root to the pet's pivot (negative: lower)
	Smoothing: number, -- catch-up rate per second (higher follows tighter)
	Teleport: number, -- further than this (respawn, teleport) and the pet jumps to its slot
	Bob: number, -- idle bob amplitude in studs
	BobSpeed: number, -- bobs per second
}
export type Config = {
	Capacity: number,
	EquipSlots: number,
	StarterPet: string,
	ModelFolder: string,
	Pets: { [string]: Pet },
	Placeholders: { [string]: Placeholder },
	Follow: Follow,
}

local Config: Config = {
	Capacity = 50, -- pets a player can own (every copy counts)
	EquipSlots = 3, -- pets following at once
	-- Granted and equipped once on a player's first join (Redeemed.Pet_Starter); "" for none.
	StarterPet = "Pup",
	ModelFolder = "PetModels",
	-- Ids are saved: never rename one, and never use a comma (the EquippedPets attribute is comma-joined).
	Pets = {
		Pup = { Name = "Pup", Order = 1, Model = "Pup" },
		Kitty = { Name = "Kitty", Order = 2, Model = "Kitty" },
		Bunny = { Name = "Bunny", Order = 3, Model = "Bunny" },
		Cube = { Name = "Cube", Order = 4, Model = "Cube" },
	},
	Placeholders = {
		Pup = { Shape = "Ball", Size = 1.8, Body = { 255, 170, 90 }, Ears = true },
		Kitty = { Shape = "Ball", Size = 1.6, Body = { 255, 120, 170 }, Ears = true },
		Bunny = { Shape = "Ball", Size = 1.5, Body = { 120, 200, 255 }, Ears = true },
		Cube = { Shape = "Block", Size = 1.6, Body = { 110, 220, 160 }, Ears = false },
	},
	Follow = {
		Distance = 4,
		Spacing = 3,
		PerRow = 3,
		Height = -1.6,
		Smoothing = 8,
		Teleport = 40,
		Bob = 0.3,
		BobSpeed = 0.8,
	},
}

return table.freeze(Config)
