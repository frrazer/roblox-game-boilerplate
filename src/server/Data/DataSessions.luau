--!strict

local ServerScriptService = game:GetService("ServerScriptService")
local Accord = require(ServerScriptService.ServerPackages.Accord)
local PlayerData = require(script.Parent.PlayerData)

export type Hooks = {
	IsPresent: (Player) -> boolean,
	Releasing: (Player, PlayerData.Data) -> (),
	Refreshed: (Player, PlayerData.Data) -> (),
	Ended: (Player) -> (),
}

local DataSessions = {}
DataSessions.__index = DataSessions

function DataSessions.new(store: Accord.Store, hooks: Hooks)
	return setmetatable({
		_store = store,
		_hooks = hooks,
		_profiles = {} :: { [Player]: Accord.ProfileSession },
		_loading = {} :: { [Player]: boolean },
		_releasing = {} :: { [Player]: boolean },
		_closed = false,
	}, DataSessions)
end

local function finish(profile: Accord.ProfileSession)
	task.spawn(function()
		local ok, failure = (pcall :: any)(profile.EndSessionAsync, profile)
		if not ok then
			warn(`[DataService] Release failed for {profile.Key}: {tostring(failure)}`)
		end
	end)
end

function DataSessions.Load(self: DataSessions, player: Player)
	local hooks = self._hooks
	if self._closed or self._loading[player] or self._profiles[player] or not hooks.IsPresent(player) then
		return
	end
	self._loading[player] = true
	local ok, result, reason = pcall(self._store.StartPlayerSessionAsync, self._store, player)
	self._loading[player] = nil
	if not ok or not result then
		if not ok or (reason ~= "PlayerLeft" and reason ~= "Closed") then
			warn(`[DataService] Load failed for {player.UserId}: {tostring(if ok then reason else result)}`)
		end
		if not self._closed and hooks.IsPresent(player) then
			player:Kick("Your data couldn't be loaded. Please rejoin.")
		end
		return
	end
	local profile = result :: Accord.ProfileSession
	local data = profile.Data :: any
	if self._closed or not hooks.IsPresent(player) then
		finish(profile)
		return
	end
	if not PlayerData.Validate(data) then
		warn(`[DataService] Unsupported or invalid data for {player.UserId}; progress was not reset`)
		finish(profile)
		player:Kick("Your saved data couldn't be opened. Please try again later.")
		return
	end
	PlayerData.Migrate(data)
	profile:Reconcile()
	local released = false
	profile:OnSave(function(closing)
		if not closing or self._profiles[player] ~= profile then
			return
		end
		if not released then
			released = true
			self._releasing[player] = true
			local fired, failure = (pcall :: any)(hooks.Releasing, player, data)
			self._releasing[player] = nil
			if not fired then
				warn(`[DataService] Release handler failed for {player.UserId}: {tostring(failure)}`)
			end
		end
		data.LastSeenAt = os.time()
	end)
	profile:OnRefresh(function()
		released = false
		if self._profiles[player] == profile then
			hooks.Refreshed(player, data)
		end
	end)
	profile:OnSessionEnd(function(why)
		if self._profiles[player] ~= profile then
			return
		end
		self._profiles[player] = nil
		hooks.Ended(player)
		if why ~= "Closed" and not self._closed and hooks.IsPresent(player) then
			player:Kick("Your data session ended. Please rejoin.")
		end
	end)
	if not profile:IsActive() then
		player:Kick("Your data session ended. Please rejoin.")
		return
	end
	self._profiles[player] = profile
end

function DataSessions.GetSession(self: DataSessions, player: Player): Accord.ProfileSession?
	local profile = self._profiles[player]
	if not profile then
		return nil
	end
	if self._releasing[player] then
		return profile
	end
	if self._closed or not self._hooks.IsPresent(player) or not profile:IsActive() then
		return nil
	end
	return profile
end

function DataSessions.GetData(self: DataSessions, player: Player): PlayerData.Data?
	local profile = self:GetSession(player)
	return if profile then profile.Data :: any else nil
end

function DataSessions.RequestSave(self: DataSessions, player: Player): boolean
	local profile = self:GetSession(player)
	if not profile then
		return false
	end
	task.spawn(function()
		local ok, failure = (pcall :: any)(profile.SaveAsync, profile)
		if not ok then
			warn(`[DataService] Save failed for {player.UserId}: {tostring(failure)}`)
		end
	end)
	return true
end

function DataSessions.WaitForSave(self: DataSessions, player: Player, saved: (any) -> boolean): boolean
	local profile = self:GetSession(player)
	if not profile then
		return false
	end
	local deadline = os.clock() + 25
	repeat
		local ok, success = (pcall :: any)(profile.SaveAsync, profile)
		if ok and success then
			return saved(profile.Data)
		end
		if self._profiles[player] ~= profile or not profile:IsActive() then
			return false
		end
		task.wait(0.5)
	until os.clock() >= deadline
	return false
end

function DataSessions.Destroy(self: DataSessions)
	self._closed = true
	local ok, failure = (pcall :: any)(self._store.Destroy, self._store)
	if not ok then
		warn(`[DataService] Shutdown save failed: {tostring(failure)}`)
	end
end

export type DataSessions = typeof(DataSessions.new({} :: any, {} :: any))

return DataSessions
