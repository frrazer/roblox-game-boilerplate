--!strict
-- The save guards around ProfileStore: a damaged DataStore envelope is refused inside the UpdateAsync transform and
-- left untouched, and DataService:Set only writes public, known keys to both the replica and the profile.
local H = require("./lib/harness")
local PlayerData = require("../src/server/Data/PlayerData")
local Guard = require("../src/server/Data/GuardedProfileStore")

-- GuardedProfileStore ---------------------------------------------------------
local function present(): boolean
	return false
end
local options = { Cancel = present }
local stored: any
local store = { is_ready = true, Direct = 0 }
store.data_store = {
	UpdateAsync = function(_self, _key, transform)
		local value = transform(stored, {})
		if value ~= nil then
			stored = value
		end
		return value
	end,
}
-- Like ProfileStore 1.0.3: retries until a value is written or the caller cancels; an unknown value is replaced.
function store.StartSessionAsync(self, key, params)
	if self == store then
		store.Direct += 1
	end
	while not params.Cancel() do
		local value = self.data_store:UpdateAsync(key, function(current)
			return if type(current) == "table"
				then current
				else { Data = {}, MetaData = {}, GlobalUpdates = {} }
		end)
		if value then
			return { Data = value.Data }
		end
	end
	return nil
end
local guarded = Guard(store, function()
	return "Access"
end)
local healthy = { Data = { Cash = 5 }, MetaData = {}, GlobalUpdates = {} }
stored = healthy
assert(guarded:StartSessionAsync("Player_1", options).Data.Cash == 5)
stored = nil
assert(guarded:StartSessionAsync("Player_1", options), "a new player gets a profile")
for _, damaged in
	{ 42, "text", {}, { Data = { Cash = 5 } }, { Data = { Cash = 5 }, GlobalUpdates = {} } } :: { any }
do
	stored = damaged
	local ok, problem = pcall(guarded.StartSessionAsync, guarded, "Player_1", options)
	assert(not ok and string.find(tostring(problem), "DamagedProfileEnvelope"), "refused")
	assert(stored == damaged, "the damaged save is left as it was")
end
assert(store.Direct == 0)
Guard(store, function()
	return "NoAccess"
end):StartSessionAsync("Player_1", options)
assert(store.Direct == 1, "without DataStores, ProfileStore's in-memory backend is used directly")

-- DataService -----------------------------------------------------------------
local replicaSets = 0
local players = { PlayerAdded = H.signal(), PlayerRemoving = H.signal() }
function players.GetPlayers()
	return {}
end
local save = table.clone(PlayerData.Template) :: any
save.Settings = table.clone(save.Settings)
local ended = false
local DataService = H.load("src/server/Services/DataService.luau", {
	Players = players,
	RunService = {
		IsStudio = function()
			return true
		end,
	},
	ReplicatedStorage = { Packages = { Signal = { new = H.signal } } },
	ServerScriptService = {
		ServerPackages = {
			ProfileStore = {
				DataStoreState = "Access",
				New = function()
					return {}
				end,
			},
		},
		ReplicaServer = {
			ReadyPlayers = {},
			NewReadyPlayer = H.signal(),
			Token = function() end,
			New = function(params)
				return {
					Data = params.Data,
					Destroy = function() end,
					Set = function(self, path, value)
						replicaSets += 1
						local parent = self.Data
						for index = 1, #path - 1 do
							parent = parent[path[index]]
						end
						parent[path[#path]] = value
					end,
				}
			end,
		},
	},
}, {
	script = {
		Parent = {
			Parent = {
				Data = {
					PlayerData = PlayerData,
					GuardedProfileStore = Guard,
					DataSessions = {
						new = function()
							return {
								Load = function() end,
								Release = function() end,
								Destroy = function() end,
								GetData = function()
									return if ended then nil else save
								end,
							}
						end,
					},
				},
			},
		},
	},
})
DataService:Init({})
DataService:Start()
local player = H.player()
player.Parent = players
local releases = 0
DataService.PlayerReleasing:Connect(function(_player, data)
	assert(data == save, "the release hands over the data")
	releases += 1
end)
assert(not DataService:Set(player, { "Cash" }, 5), "nothing is writable before the replica exists")
players.PlayerAdded:Fire(player)
assert(DataService:Set(player, { "Cash" }, 5) and save.Cash == 5 and replicaSets == 1)
assert(DataService:Set(player, { "Cash" }, 5) and replicaSets == 1, "an unchanged value is not sent")
assert(DataService:Set(player, { "Settings", "MusicVolume" }, 0.2) and save.Settings.MusicVolume == 0.2)
for key in PlayerData.Private do
	assert(not DataService:Set(player, { key }, 1), `{key} is private`)
end
local ok, problem = pcall(DataService.Set, DataService, player, { "Csah" }, 1)
assert(
	not ok and string.find(tostring(problem), "Csah") and save.Csah == nil,
	"a typo is an error, not a save"
)
assert(DataService:AdjustCash(player, -5) and save.Cash == 0 and not DataService:AdjustCash(player, -1))
assert(not DataService:AdjustCash(player, 0.5) and not DataService:AdjustCash(player, 0 / 0))
-- PlayerReleasing answers PlayerLoaded once, even when another server took the session first.
ended = true
players.PlayerRemoving:Fire(player)
players.PlayerRemoving:Fire(player)
DataService:Destroy()
assert(releases == 1, "one release per load")
print(
	"PASS data service: damaged saves refused untouched, only known public keys written, one release per load"
)
return true
