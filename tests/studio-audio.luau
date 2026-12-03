--!strict
local Harness = require("./lib/harness")
local function instance(class: string)
	return {
		IsA = function(_self, name)
			return name == class
		end,
		Destroying = Harness.signal(),
		GetPropertyChangedSignal = function()
			return Harness.signal()
		end,
	}
end

local created = 0
local start = Harness.load("src/first/StudioAudio.luau", {}, {
	Instance = {
		new = function(class)
			created += 1
			return instance(class)
		end,
	},
})
start({
	GetService = function(_self, name)
		assert(name == "RunService", "published clients must leave all audio services alone")
		return {
			IsStudio = function()
				return false
			end,
		}
	end,
})
assert(created == 0)

local attribute = false
local changed = Harness.signal()
local group = instance("SoundGroup")
local sound: any = instance("Sound")
sound.SoundGroup = group
sound.Volume = 0.4
local output = instance("AudioDeviceOutput")
local wire: any = instance("Wire")
wire.TargetInstance = output
local function root(children)
	return {
		DescendantAdded = Harness.signal(),
		GetDescendants = function()
			return children
		end,
	}
end
local world: any = root({ sound, wire })
world.GetAttribute = function(_self, key)
	assert(key == "StudioSound")
	return attribute
end
world.GetAttributeChangedSignal = function()
	return changed
end
local services = { Workspace = world, RunService = {
	IsStudio = function()
		return true
	end,
} }
start({
	GetService = function(_self, name)
		return services[name] or root({})
	end,
})
assert(sound.SoundGroup.Volume == 0 and sound.Volume == 0.4)
assert(wire.TargetInstance ~= output)
local later: any = instance("Sound")
world.DescendantAdded:Fire(later)
assert(later.SoundGroup == sound.SoundGroup)
attribute = true
changed:Fire()
assert(sound.SoundGroup == group and later.SoundGroup == nil and wire.TargetInstance == output)
attribute = false
changed:Fire()
assert(sound.SoundGroup.Volume == 0 and later.SoundGroup == sound.SoundGroup)
print("PASS studio audio: live bypass, Studio default mute, late sounds, opt-in and restore")
return true
