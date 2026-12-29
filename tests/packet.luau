--!strict
-- Packet's server transport, driven through its remote: byte budget across frames,
-- malformed and unbuffered messages, limits applied before scheduling, and a handler that fails.
local H = require("./lib/harness")
local now = 0
local RateLimit = H.load("src/shared/Utils/RateLimit.luau", {}, {
	os = {
		clock = function()
			return now
		end,
	},
})

local U8 = 0 -- cursor over the message being decoded
local message = buffer.create(0)
local function readU8(): number
	U8 += 1
	return buffer.readu8(message, U8 - 1)
end
local deferred = {}
local imports, scheduled, warnings = 0, 0, {}
local frame, leaving = H.signal(), H.signal()
local remote = { OnServerEvent = H.signal(), FireClient = function() end }
local signals = {
	new = function()
		local signal = H.signal()
		signal.FireDeferred = signal.Fire
		return signal
	end,
}
local Packet = H.load("src/shared/Packet/init.luau", {
	RunService = {
		IsServer = function()
			return true
		end,
		IsStudio = function()
			return false
		end,
		Heartbeat = frame,
	},
	Players = { PlayerRemoving = leaving },
}, {
	script = {
		SetAttribute = function() end,
		Parent = { Packages = { Signal = signals }, Utils = { RateLimit = RateLimit } },
		Task = {
			Defer = function(_self, callback, ...)
				scheduled += 1
				callback(...)
			end,
		},
		Types = {
			Types = { NumberU8 = "NumberU8" },
			Reads = { NumberU8 = readU8 },
			Writes = { NumberU8 = function() end },
			Import = function(cursor)
				imports += 1
				message, U8 = cursor.Buffer, 0
			end,
			Export = function()
				return { Buffer = buffer.create(1), BufferOffset = 0, Instances = {}, InstancesOffset = 0 }
			end,
			Ended = function()
				return U8 >= buffer.len(message)
			end,
		},
	},
	Instance = {
		new = function()
			return remote
		end,
	},
	Random = {
		new = function()
			return {
				NextInteger = function()
					return 1
				end,
			}
		end,
	},
	workspace = { SetAttribute = function() end },
	warn = function(text)
		table.insert(warnings, text)
	end,
	typeof = function(value)
		return if type(value) == "buffer" then "buffer" else type(value)
	end,
	task = {
		spawn = function(callback)
			local thread = coroutine.create(callback)
			assert(coroutine.resume(thread))
			return thread
		end,
		defer = function(callback)
			table.insert(deferred, callback)
		end,
		cancel = function() end,
	},
})

local event = Packet("Event", "NumberU8"):RateLimit(100, 1)
local request = Packet("Request"):Response("NumberU8"):RateLimit(2, 1)
local function flush()
	for _, callback in deferred do
		if type(callback) == "thread" then
			assert(coroutine.resume(callback))
		else
			callback()
		end
	end
	table.clear(deferred)
end
flush() -- picks the channel, as the first deferred call does at startup

local received = 0
event.OnServerEvent:Connect(function()
	received += 1
end)
local function send(player, bytes: { number }, ...)
	local payload = buffer.create(#bytes)
	for index, byte in bytes do
		buffer.writeu8(payload, index - 1, byte)
	end
	remote.OnServerEvent:Fire(player, payload, ...)
end
local alice, bob = H.player(1), H.player(2)
alice.Parent, bob.Parent = {}, {}
local EVENT, REQUEST = 0, 1

send(alice, { EVENT, 7 })
assert(received == 1, "a well-formed event arrives")
send(alice, { 200, EVENT, 7 })
send(alice, { REQUEST, 130 })
assert(received == 1, "an unknown packet or an unasked response is dropped without an error")
local before = imports
send(alice, {})
send(alice, { EVENT, 7 }, { {} })
remote.OnServerEvent:Fire(alice, EVENT, 7)
assert(imports == before and received == 1, "empty, instance-carrying and unbuffered messages are never read")

-- Requests over the limit are dropped before a thread is scheduled; a failing handler is reported.
request.OnServerInvoke = function()
	error("handler bug")
end
send(alice, { REQUEST, 1, REQUEST, 2, REQUEST, 3, REQUEST, 4, EVENT, 7 })
assert(scheduled == 2 and #warnings == 2, "only the allowed requests run, and their failure is reported")
assert(received == 2, "what follows in the same message is still read")

-- The byte budget is per second and per player, not per frame.
remote.OnServerEvent:Fire(bob, buffer.create(8_000))
before = imports
frame:Fire(0.1)
flush()
send(bob, { EVENT, 7 })
assert(imports == before, "a new frame does not refill the budget")
now += 0.5
send(bob, { EVENT, 7 })
assert(imports == before + 1, "time does")
leaving:Fire(bob)
remote.OnServerEvent:Fire(bob, buffer.create(8_000))
assert(imports == before + 2, "a leaving player's budget is dropped")
print("PASS Packet transport: byte budget, malformed messages, request limits and failing handlers")
return true
