--!strict
-- Loads a real server service under Lune with stubbed engine globals, data and dependency services,
-- so its rules run headlessly.; extend only when a suite needs more.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Harness = {}

function Harness.signal()
	local listeners = {}
	return {
		Connect = function(_self, callback)
			table.insert(listeners, callback)
			return {
				Disconnect = function()
					table.remove(listeners, table.find(listeners, callback))
				end,
			}
		end,
		Once = function(self, callback)
			local connection
			connection = self:Connect(function(...)
				connection:Disconnect()
				callback(...)
			end)
			return connection
		end,
		Fire = function(_self, ...)
			for _, callback in table.clone(listeners) do
				callback(...)
			end
		end,
		DisconnectAll = function()
			table.clear(listeners)
		end,
	}
end

function Harness.player(userId: number?)
	local attributes = {}
	return {
		UserId = userId or 1,
		Name = "Tester",
		DisplayName = "Tester",
		SetAttribute = function(_self, key, value)
			attributes[key] = value
		end,
		GetAttribute = function(_self, key)
			return attributes[key]
		end,
	}
end

-- A Trove stand-in (ReplicatedStorage.Packages.Trove): Clean disconnects or destroys what was added and calls
-- added functions. Threads (task.spawn is a no-op here, so nil) are ignored.
function Harness.trove()
	return {
		new = function()
			local items: { any } = {}
			return {
				Add = function(_self, item)
					if item ~= nil then
						table.insert(items, item)
					end
					return item
				end,
				Clean = function()
					for _, item in items do
						if type(item) == "function" then
							item()
						elseif type(item) == "table" and item.Disconnect then
							item:Disconnect()
						elseif type(item) == "table" and item.Destroy then
							item:Destroy()
						end
					end
					table.clear(items)
				end,
			}
		end,
	}
end

-- A dependency service stub: every method call succeeds and is recorded as { Method, Args }.
function Harness.spy()
	local spy = { Calls = {} :: { { Method: string, Args: { any } } } }
	return setmetatable(spy, {
		__index = function(_, method: string)
			return function(_self, ...)
				table.insert(spy.Calls, { Method = method, Args = { ... } })
				return true
			end
		end,
	})
end

-- A controllable server clock; pass `clock.os` as the `os` global of the loaded service.
function Harness.clock(start: number)
	local clock = { Now = start }
	function clock.Advance(self, seconds: number)
		self.Now += seconds
	end
	clock.os = setmetatable({
		time = function()
			return clock.Now
		end,
	}, { __index = os })
	return clock
end

-- A DataService stub over one data table. Records every write so tests can check which path changed.
function Harness.dataService(data: { [string]: any })
	local service = {
		Writes = {} :: { { Path: { any }, Value: any } },
		PlayerLoaded = Harness.signal(),
		PlayerReleasing = Harness.signal(),
		Changed = Harness.signal(),
		Loaded = true,
	}
	function service.GetData(self)
		return if self.Loaded then data else nil
	end
	function service.Set(self, player, path, value)
		if not self.Loaded then
			return false
		end
		local parent = data
		for index = 1, #path - 1 do
			parent = parent[path[index]]
		end
		parent[path[#path]] = value
		table.insert(self.Writes, { Path = table.clone(path), Value = value })
		self.Changed:Fire(player, path, value)
		return true
	end
	function service.AdjustCash(self, player, amount)
		local nextBalance = data.Cash + amount
		if amount % 1 ~= 0 or nextBalance < 0 or nextBalance > 9007199254740991 then
			return false
		end
		return self:Set(player, { "Cash" }, nextBalance)
	end
	return service
end

-- Server shutdown as BindToClose runs it: Lifecycle destroys `systems` in reverse order, then DataService
-- (registered first, destroyed last) fires PlayerReleasing for each player still in and disconnects its signals.
function Harness.shutdown(dataService: any, systems: { any }, players: { any })
	for index = #systems, 1, -1 do
		systems[index]:Destroy()
	end
	for _, player in players do
		local data = dataService:GetData(player)
		if data then
			dataService.PlayerReleasing:Fire(player, data)
		end
	end
	dataService.PlayerLoaded:DisconnectAll()
	dataService.PlayerReleasing:DisconnectAll()
	dataService.Changed:DisconnectAll()
end

-- Loads a service file with `game:GetService(name)` answered from `engine` and `require` returning
-- its argument, so `require(ReplicatedStorage.X.Y)` resolves to the table at engine.ReplicatedStorage.X.Y.
-- `environment` overrides or adds globals (a stubbed `os` clock, `script`, `warn`...).
function Harness.load(path: string, engine: { [string]: any }, environment: { [string]: any }?)
	local env: { [string]: any } = {
		game = {
			GetService = function(_self, name)
				return engine[name] or {
					GetPlayers = function()
						return {}
					end,
				}
			end,
		},
		require = function(module)
			return module
		end,
		task = {
			spawn = function() end,
			defer = function() end,
			wait = function() end,
		},
		Enum = setmetatable({}, {
			__index = function(_, enum)
				return setmetatable({}, {
					__index = function(_, item)
						return `{enum}.{item}`
					end,
				})
			end,
		}),
	}
	for key, value in environment or {} do
		env[key] = value
	end
	return luau.load(fs.readFile(path), { environment = env })()
end

return Harness
