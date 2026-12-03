--!strict

-- Each removable feature's fields sit in its marked blocks (tools/features/features.json). Removing a field never
-- breaks old saves: Validate only checks known keys.
export type Data = {
	SchemaVersion: number,
	Cash: number,
	LastSeenAt: number,
	Receipts: { [string]: number },
	-- Volumes and display toggles; SoundController reads them even without the Settings menu.
	Settings: { [string]: number },
	-- One-time grants already given (promo codes, social rewards, the starter pet: name -> true).
	Redeemed: { [string]: boolean },
	-- feature: inventory
	-- Owned catalog items (Config/ShopCatalog id -> true) and the one equipped, "" for none.
	Inventory: { [string]: boolean },
	Equipped: string,
	-- end feature: inventory
	-- feature: daily
	Daily: { LastClaimDay: number, Streak: number },
	-- end feature: daily
	-- feature: tutorial
	-- First-minute tutorial (Config/Tutorial): step ids done, PetGiven, Rewarded, and Done once finished (never shown again).
	Tutorial: { [string]: boolean },
	-- end feature: tutorial
	-- feature: pets
	-- Pets (src/shared/Pets): owned copies per pet id, equipped ids in slot order (one entry per copy).
	Pets: { Owned: { [string]: number }, Equipped: { string } },
	-- end feature: pets
	-- feature: quests
	-- Daily quests of one UTC day (Utils/DailyQuests): progress and claims per Config/Quests id.
	Quests: { Day: number, Progress: { [string]: number }, Claimed: { [string]: boolean } },
	-- end feature: quests
}

local PlayerData = {}

PlayerData.Template = {
	SchemaVersion = 1,
	Cash = 0,
	LastSeenAt = 0,
	Receipts = {},
	-- Volumes are 0..1; toggles (LowGraphics, ReduceMotion) are 0 or 1.
	Settings = { MusicVolume = 0.5, SfxVolume = 0.8, LowGraphics = 0, ReduceMotion = 0 },
	Redeemed = {},
	-- feature: inventory
	Inventory = {},
	Equipped = "",
	-- end feature: inventory
	-- feature: daily
	Daily = { LastClaimDay = 0, Streak = 0 },
	-- end feature: daily
	-- feature: tutorial
	Tutorial = {},
	-- end feature: tutorial
	-- feature: pets
	Pets = { Owned = {}, Equipped = {} },
	-- end feature: pets
	-- feature: quests
	Quests = { Day = 0, Progress = {}, Claimed = {} },
	-- end feature: quests
} :: Data

local function natural(value: any): boolean
	return type(value) == "number"
		and value == value
		and math.abs(value) < math.huge
		and value >= 0
		and value % 1 == 0
end

-- Server bookkeeping: saved, never replicated to the client, never changed through DataService:Set.
PlayerData.Private = table.freeze({ SchemaVersion = true, LastSeenAt = true, Receipts = true })

-- The table given to the player's replica: every non-private key. Nested tables are shared
-- with the profile, so nested changes made through the replica are saved too. DataService:Set
-- copies top-level values back to the profile.
function PlayerData.PublicView(data: { [string]: any }): { [string]: any }
	local view = {}
	for key, value in data do
		if not PlayerData.Private[key] then
			view[key] = value
		end
	end
	return view
end

local function volume(value: any): boolean
	return type(value) == "number" and value >= 0 and value <= 1
end

-- Settings stored as 0 (off) or 1 (on) rather than a 0..1 volume.
PlayerData.Toggles = table.freeze({ LowGraphics = true, ReduceMotion = true })

-- Server-side check for a setting sent by a client. Returns the value to store, or nil to reject.
function PlayerData.CleanSetting(name: any, value: any): number?
	if type(name) ~= "string" or PlayerData.Template.Settings[name] == nil or type(value) ~= "number" then
		return nil
	end
	if value ~= value then
		return nil
	end
	if PlayerData.Toggles[name] then
		return if value >= 0.5 then 1 else 0
	end
	return math.clamp(math.round(value * 100) / 100, 0, 1)
end

function PlayerData.Validate(data: any): boolean
	if type(data) ~= "table" or (data.SchemaVersion ~= nil and data.SchemaVersion ~= 1) then
		return false
	end
	for _, key in { "Cash", "LastSeenAt" } do
		if data[key] ~= nil and not natural(data[key]) then
			return false
		end
	end
	if data.Receipts ~= nil then
		if type(data.Receipts) ~= "table" then
			return false
		end
		for purchaseId, grantedAt in data.Receipts do
			if type(purchaseId) ~= "string" or #purchaseId == 0 or not natural(grantedAt) then
				return false
			end
		end
	end
	-- feature: inventory
	if data.Inventory ~= nil then
		if type(data.Inventory) ~= "table" then
			return false
		end
		for itemId, owned in data.Inventory do
			if type(itemId) ~= "string" or owned ~= true then
				return false
			end
		end
	end
	if data.Equipped ~= nil and type(data.Equipped) ~= "string" then
		return false
	end
	-- end feature: inventory
	-- feature: pets
	-- Pets: PetService cleans unknown or over-equipped entries on load; only the shape is checked here.
	if data.Pets ~= nil then
		local pets = data.Pets
		if
			type(pets) ~= "table"
			or type(pets.Owned or {}) ~= "table"
			or type(pets.Equipped or {}) ~= "table"
		then
			return false
		end
		for id, count in pets.Owned or {} do
			if type(id) ~= "string" or not natural(count) then
				return false
			end
		end
		for _, id in pets.Equipped or {} do
			if type(id) ~= "string" then
				return false
			end
		end
	end
	-- end feature: pets
	local sets = { "Redeemed" }
	-- feature: tutorial
	table.insert(sets, "Tutorial")
	-- end feature: tutorial
	for _, key in sets do
		local set = data[key]
		if set ~= nil then
			if type(set) ~= "table" then
				return false
			end
			for name, done in set do
				if type(name) ~= "string" or done ~= true then
					return false
				end
			end
		end
	end
	if data.Settings ~= nil then
		if type(data.Settings) ~= "table" then
			return false
		end
		-- Unknown keys are tolerated so removing a setting never locks players out.
		for _, value in data.Settings do
			if not volume(value) then
				return false
			end
		end
	end
	-- feature: daily
	if data.Daily ~= nil then
		if type(data.Daily) ~= "table" then
			return false
		end
		for _, key in { "LastClaimDay", "Streak" } do
			if data.Daily[key] ~= nil and not natural(data.Daily[key]) then
				return false
			end
		end
	end
	-- end feature: daily
	-- feature: quests
	if data.Quests ~= nil then
		local quests = data.Quests
		if type(quests) ~= "table" or (quests.Day ~= nil and not natural(quests.Day)) then
			return false
		end
		for _, key in { "Progress", "Claimed" } do
			local set = quests[key]
			if set ~= nil then
				if type(set) ~= "table" then
					return false
				end
				for id, value in set do
					local valid = if key == "Progress" then natural(value) else value == true
					if type(id) ~= "string" or not valid then
						return false
					end
				end
			end
		end
	end
	-- end feature: quests
	return true
end

function PlayerData.Migrate(_data: any) end

return PlayerData
