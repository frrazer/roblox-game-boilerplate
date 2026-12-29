--!strict

-- Pets (docs/features/pets.md): the roster, the inventory capacity and equip slots, the starter pet and how
-- followers move. Pure data, read by PetService, PetController, the client Page and tests/Features/Pets/pets.luau.
--
-- Models are data-driven: a pet's `Model` names a Model in the `ModelFolder` folder next to this module
-- (src/shared/Features/Pets/Models, file-backed CC0-based models); when that model is missing, or its meshes are not uploaded
-- yet (an empty MeshId), the client builds `Placeholders[Model]` from primitives. `Motion[Model]` is how it lives
-- (Living.luau): a pet with `Living = true` must have an idle motion and a reaction, or tests/Features/Pets/pets-living fails.
export type Pet = { Name: string, Order: number, Model: string, Living: boolean }
-- Same shapes as Living.Idle / Living.React (documented there).
export type Idle = {
	Bob: number,
	BobSpeed: number,
	Sway: number,
	SwaySpeed: number,
	Wag: number,
	WagSpeed: number,
	WagPart: string,
}
export type React = { Hop: number, Spin: number, Duration: number }
export type Motion = { Idle: Idle?, React: React? }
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
}
export type Config = {
	Capacity: number,
	EquipSlots: number,
	StarterPet: string,
	ModelFolder: string,
	Pets: { [string]: Pet },
	Placeholders: { [string]: Placeholder },
	Motion: { [string]: Motion },
	Follow: Follow,
}

local Config: Config = {
	Capacity = 50, -- pets a player can own (every copy counts)
	EquipSlots = 3, -- pets following at once
	-- Granted and equipped once on a player's first join (Redeemed.Pet_Starter); "" for none.
	StarterPet = "Pup",
	ModelFolder = "Models",
	-- Ids are saved: never rename one, and never use a comma (the EquippedPets attribute is comma-joined).
	Pets = {
		Pup = { Name = "Pup", Order = 1, Model = "Pup", Living = true },
		Kitty = { Name = "Kitty", Order = 2, Model = "Kitty", Living = true },
		Bunny = { Name = "Bunny", Order = 3, Model = "Bunny", Living = true },
		Cube = { Name = "Cube", Order = 4, Model = "Cube", Living = true },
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
	},
	-- Idle plays while the pet follows; React plays when it is equipped and each time its owner jumps.
	-- Reduce motion turns both off. Wag needs a part named WagPart with a Pivot attachment (authored models).
	Motion = {
		Pup = {
			Idle = {
				Bob = 0.3,
				BobSpeed = 0.8,
				Sway = 5,
				SwaySpeed = 0.4,
				Wag = 28,
				WagSpeed = 2.2,
				WagPart = "Tail",
			},
			React = { Hop = 1.6, Spin = 1, Duration = 0.6 },
		},
		Kitty = {
			Idle = {
				Bob = 0.25,
				BobSpeed = 0.7,
				Sway = 6,
				SwaySpeed = 0.35,
				Wag = 18,
				WagSpeed = 1.2,
				WagPart = "Tail",
			},
			React = { Hop = 1.4, Spin = 1, Duration = 0.6 },
		},
		Bunny = {
			Idle = {
				Bob = 0.35,
				BobSpeed = 1,
				Sway = 4,
				SwaySpeed = 0.5,
				Wag = 0,
				WagSpeed = 0,
				WagPart = "Tail",
			},
			React = { Hop = 2, Spin = 1, Duration = 0.55 },
		},
		Cube = {
			Idle = {
				Bob = 0.3,
				BobSpeed = 0.8,
				Sway = 8,
				SwaySpeed = 0.3,
				Wag = 0,
				WagSpeed = 0,
				WagPart = "Tail",
			},
			React = { Hop = 1.2, Spin = 1, Duration = 0.6 },
		},
	},
}

return table.freeze(Config)
