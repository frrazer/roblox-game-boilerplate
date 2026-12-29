--!strict

-- Pure pet rules shared by PetService (decides) and the client Page (displays), tested in tests/Features/Pets/pets.luau.
-- State is the saved PlayerData.Pets: owned copies per pet id, and the equipped ids in slot order (an id
-- appears once per equipped copy). Functions that change a state mutate it; callers pass a Copy.
local Rules = {}

export type State = { Owned: { [string]: number }, Equipped: { string } }
export type Result = "Ok" | "UnknownPet" | "Full" | "NotOwned" | "AllEquipped" | "SlotsFull" | "NotEquipped"
export type Entry = { Id: string, Name: string, Copy: number, Equipped: boolean }
type Config = { Capacity: number, EquipSlots: number, Pets: { [string]: any } }

local function natural(value: any): boolean
	return type(value) == "number" and value == value and value >= 1 and value < 2 ^ 53 and value % 1 == 0
end

function Rules.Known(config: Config, id: any): boolean
	return type(id) == "string" and rawget(config.Pets, id) ~= nil
end

function Rules.New(): State
	return { Owned = {}, Equipped = {} }
end

function Rules.Copy(state: State): State
	return { Owned = table.clone(state.Owned), Equipped = table.clone(state.Equipped) }
end

function Rules.Same(a: State, b: State): boolean
	if #a.Equipped ~= #b.Equipped then
		return false
	end
	for index, id in a.Equipped do
		if b.Equipped[index] ~= id then
			return false
		end
	end
	for id, count in a.Owned do
		if b.Owned[id] ~= count then
			return false
		end
	end
	for id in b.Owned do
		if a.Owned[id] == nil then
			return false
		end
	end
	return true
end

-- Every owned copy, including pets no longer in the config (they still take inventory room).
function Rules.Count(state: State): number
	local count = 0
	for _, owned in state.Owned do
		count += owned
	end
	return count
end

function Rules.EquippedCount(state: State, id: string): number
	local count = 0
	for _, equipped in state.Equipped do
		if equipped == id then
			count += 1
		end
	end
	return count
end

-- Collect one copy (rewards, eggs, the starter pet).
function Rules.Grant(state: State, id: any, config: Config): Result
	if not Rules.Known(config, id) then
		return "UnknownPet"
	elseif Rules.Count(state) >= config.Capacity then
		return "Full"
	end
	state.Owned[id] = (state.Owned[id] or 0) + 1
	return "Ok"
end

function Rules.Equip(state: State, id: any, config: Config): Result
	if not Rules.Known(config, id) then
		return "UnknownPet"
	end
	local owned = state.Owned[id] or 0
	if owned < 1 then
		return "NotOwned"
	elseif Rules.EquippedCount(state, id) >= owned then
		return "AllEquipped"
	elseif #state.Equipped >= config.EquipSlots then
		return "SlotsFull"
	end
	table.insert(state.Equipped, id)
	return "Ok"
end

-- Unequips one copy (the last one equipped).
function Rules.Unequip(state: State, id: any): Result
	if type(id) ~= "string" then
		return "NotEquipped"
	end
	for index = #state.Equipped, 1, -1 do
		if state.Equipped[index] == id then
			table.remove(state.Equipped, index)
			return "Ok"
		end
	end
	return "NotEquipped"
end

-- A valid state from a saved one. Owned copies of pets missing from the config are kept (re-adding the pet
-- gives them back); equipped entries must be known, owned and within the slots.
function Rules.Clean(saved: any, config: Config): State
	local state = Rules.New()
	if type(saved) ~= "table" then
		return state
	end
	if type(saved.Owned) == "table" then
		for id, count in saved.Owned do
			if type(id) == "string" and natural(count) then
				state.Owned[id] = count
			end
		end
	end
	if type(saved.Equipped) == "table" then
		for _, id in saved.Equipped do
			if #state.Equipped >= config.EquipSlots then
				break
			end
			if Rules.Known(config, id) and Rules.EquippedCount(state, id) < (state.Owned[id] or 0) then
				table.insert(state.Equipped, id)
			end
		end
	end
	return state
end

-- The EquippedPets player attribute every client builds followers from.
function Rules.Encode(equipped: { string }): string
	return table.concat(equipped, ",")
end

function Rules.Decode(text: any, config: Config): { string }
	local ids = {}
	if type(text) ~= "string" then
		return ids
	end
	for id in string.gmatch(text, "[^,]+") do
		if #ids >= config.EquipSlots then
			break
		end
		if Rules.Known(config, id) then
			table.insert(ids, id)
		end
	end
	return ids
end

-- The inventory list: one entry per owned copy of a configured pet, in the pet's Order, equipped copies first.
function Rules.Entries(state: State, config: Config): { Entry }
	local ids = {}
	for id, count in state.Owned do
		if Rules.Known(config, id) and count > 0 then
			table.insert(ids, id)
		end
	end
	table.sort(ids, function(a, b)
		local first, second = config.Pets[a].Order, config.Pets[b].Order
		return if first == second then a < b else first < second
	end)
	local entries = {}
	for _, id in ids do
		local equipped = Rules.EquippedCount(state, id)
		for copy = 1, state.Owned[id] do
			table.insert(
				entries,
				{ Id = id, Name = config.Pets[id].Name, Copy = copy, Equipped = copy <= equipped }
			)
		end
	end
	return entries
end

return Rules
