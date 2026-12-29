--!strict

-- The core's saved fields. A feature's come from its own Data module (src/server/Features/<Name>/Data.luau), added by
-- the Registry through Register. Removing a feature never breaks old saves: Validate only checks known keys.
export type Data = {
	SchemaVersion: number,
	Cash: number,
	LastSeenAt: number,
	Receipts: { [string]: number },
	-- Volumes and display toggles; SoundController reads them even without the Settings menu.
	Settings: { [string]: number },
	-- One-time grants already given (promo codes, social rewards, the starter pet: name -> true).
	Redeemed: { [string]: boolean },
	-- Each feature's own fields.
	[string]: any,
}

-- A feature's fields: their starting values and a check of what a save holds for them (each may be nil in an old one).
export type Fields = { Template: { [string]: any }, Validate: (data: any) -> boolean }

local PlayerData = {}
local features: { Fields } = {}

PlayerData.Template = {
	SchemaVersion = 1,
	Cash = 0,
	LastSeenAt = 0,
	Receipts = {},
	-- Volumes are 0..1; toggles (LowGraphics, ReduceMotion) are 0 or 1.
	Settings = { MusicVolume = 0.5, SfxVolume = 0.8, LowGraphics = 0, ReduceMotion = 0 },
	Redeemed = {},
} :: Data

-- Adds a feature's fields. Called before DataService starts; two features cannot own the same key.
function PlayerData.Register(fields: Fields)
	for key, value in fields.Template do
		assert((PlayerData.Template :: any)[key] == nil, `PlayerData.{key} is already defined`);
		(PlayerData.Template :: any)[key] = value
	end
	table.insert(features, fields)
end

-- A whole number, 0 or more.
function PlayerData.IsNatural(value: any): boolean
	return type(value) == "number"
		and value == value
		and math.abs(value) < math.huge
		and value >= 0
		and value % 1 == 0
end

-- A set of names: { [string]: true }.
function PlayerData.IsSet(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	for name, present in value do
		if type(name) ~= "string" or present ~= true then
			return false
		end
	end
	return true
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
		if data[key] ~= nil and not PlayerData.IsNatural(data[key]) then
			return false
		end
	end
	if data.Receipts ~= nil then
		if type(data.Receipts) ~= "table" then
			return false
		end
		for purchaseId, grantedAt in data.Receipts do
			if type(purchaseId) ~= "string" or #purchaseId == 0 or not PlayerData.IsNatural(grantedAt) then
				return false
			end
		end
	end
	if data.Redeemed ~= nil and not PlayerData.IsSet(data.Redeemed) then
		return false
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
	for _, fields in features do
		if not fields.Validate(data) then
			return false
		end
	end
	return true
end

function PlayerData.Migrate(_data: any) end

return PlayerData
