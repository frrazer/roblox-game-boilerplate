--!strict
-- PlatformerService loaded for real through the harness: it builds the sample course from level data,
-- checkpoints advance the stage, falling or a hazard kills, and the next character respawns at the start
-- of the current stage.
local H = require("../../lib/harness")
local Config = require("../../../src/shared/Features/Platformer/Config")
local Stages = require("../../../src/shared/Features/Platformer/Stages")
local Reach = require("../../../src/shared/Features/Platformer/Reach")
local Motion = require("../../../src/shared/Features/Platformer/Motion")
local Sample = require("../../../src/shared/Features/Platformer/Levels/Sample")

local function vector(x: number, y: number, z: number)
	return { X = x, Y = y, Z = z }
end

local created: { any } = {}
local function instance(className: string)
	local attributes = {}
	local object = { ClassName = className, Touched = H.signal(), Destroyed = false }
	function object.SetAttribute(_self, key, value)
		attributes[key] = value
	end
	function object.GetAttribute(_self, key)
		return attributes[key]
	end
	function object.Destroy(self)
		self.Destroyed = true
	end
	table.insert(created, object)
	return object
end

local function trove()
	local items = {}
	return {
		Add = function(_self, item)
			table.insert(items, item)
			return item
		end,
		Connect = function(_self, signal, callback)
			local connection = signal:Connect(callback)
			table.insert(items, connection)
			return connection
		end,
		Destroy = function(_self)
			for _, item in items do
				if item.Disconnect then
					item:Disconnect()
				else
					item:Destroy()
				end
			end
			table.clear(items)
		end,
	}
end

local globals = {
	Instance = { new = instance },
	Vector3 = { new = vector },
	CFrame = { new = vector },
	Color3 = {
		fromRGB = function(r, g, b)
			return { R = r, G = g, B = b }
		end,
	},
	workspace = {},
}

local owners: { [any]: any } = {}
local Players = {
	PlayerAdded = H.signal(),
	PlayerRemoving = H.signal(),
	GetPlayers = function()
		return {}
	end,
	GetPlayerFromCharacter = function(_self, model)
		return owners[model]
	end,
}
local RunService = { Heartbeat = H.signal() }
local Greybox = H.load("src/server/Features/Platformer/PlatformerService/Greybox.luau", {}, globals)
local environment = table.clone(globals)
environment.script = { Greybox = Greybox }
-- task.delay callbacks wait here until the test runs them (a pickup wearing off).
local delayed: { { Seconds: number, Callback: () -> () } } = {}
environment.task = {
	defer = function(callback, ...)
		callback(...)
	end,
	spawn = function(callback, ...)
		callback(...)
	end,
	delay = function(seconds, callback)
		table.insert(delayed, { Seconds = seconds, Callback = callback })
	end,
	wait = function() end,
}
local service = H.load("src/server/Features/Platformer/PlatformerService/init.luau", {
	Players = Players,
	RunService = RunService,
	ReplicatedStorage = {
		Packages = { Trove = { new = trove } },
		Features = {
			Platformer = {
				Config = Config,
				Stages = Stages,
				Reach = Reach,
				Motion = Motion,
				Levels = { Sample = Sample },
			},
		},
	},
}, environment)

local notifications = H.spy()
local telemetry = H.spy()
service:Init({ NotificationService = notifications, TelemetryService = telemetry })
service:Start()

-- The course is built from the level data: one part per platform, checkpoints and finish marked.
local checkpoints: { [number]: any } = {}
local finish, hazard, ball, boost
local platforms = 0
for _, object in created do
	if object.ClassName == "Part" then
		platforms += 1
		if object:GetAttribute("PlatformerMover") then
			ball = object
		end
		if object:GetAttribute("PlatformerPickup") then
			boost = object
		end
		local stage = object:GetAttribute("PlatformerStage")
		if stage then
			checkpoints[stage] = object
		end
		if object:GetAttribute("PlatformerFinish") then
			finish = object
		end
		if object:GetAttribute("PlatformerHazard") and not object:GetAttribute("PlatformerMover") then
			hazard = object
		end
	end
end
local expected = 0
for _, stage in Sample.Stages do
	expected += #stage.Platforms + #(stage.Hazards or {}) + #(stage.Movers or {}) + #(stage.Pickups or {})
end
assert(platforms == expected, `built {platforms} parts for {expected} level boxes`)
assert(checkpoints[1] and checkpoints[2] and checkpoints[3] and finish and hazard)
assert(checkpoints[1].Anchored and checkpoints[1].Parent ~= nil)
assert(ball and ball.Name == "Ball" and ball.Shape == "PartType.Ball" and ball.CanCollide == false)
assert(
	boost
		and boost.Name == "JumpBoost"
		and boost.CanCollide == false
		and boost:GetAttribute("PlatformerHazard") == nil
)

local function character(player)
	local humanoid = { Health = 100, JumpPower = 0, UseJumpPower = false }
	local root = { Position = vector(0, 5, 0) }
	local model = { Pivots = {} :: { any } }
	function model.FindFirstChildOfClass(_self, className)
		return if className == "Humanoid" then humanoid else nil
	end
	function model.FindFirstChild(_self, name)
		return if name == "HumanoidRootPart" then root else nil
	end
	function model.PivotTo(self, cframe)
		table.insert(self.Pivots, cframe)
	end
	owners[model] = player
	player.Character = model
	player.CharacterAdded:Fire(model)
	return model, humanoid, root
end

local function touch(part, model)
	part.Touched:Fire({ Parent = model })
end

local player = H.player(7) :: any
player.CharacterAdded = H.signal()
Players.PlayerAdded:Fire(player)

-- Before any checkpoint the core spawn is kept; the jump matches what the check proved.
local first, humanoid = character(player)
assert(#first.Pivots == 0, "no stage yet: Roblox's own spawn is kept")
assert(humanoid.UseJumpPower and humanoid.JumpPower == Config.Movement.JumpPower)
assert(service:Stage(player) == 0 and player:GetAttribute("PlatformerStage") == 0)

touch(checkpoints[1], first)
touch(checkpoints[2], first)
assert(service:Stage(player) == 2 and player:GetAttribute("PlatformerStage") == 2)
assert(#notifications.Calls == 2, "each new stage is announced once")
assert(#telemetry.Calls == 2, "each new stage is reported once")
local report = telemetry.Calls[2]
assert(
	report.Method == "StageReached"
		and report.Args[1] == player
		and report.Args[2] == 2
		and report.Args[3] == Sample.Name,
	"the stage reached goes to TelemetryService"
)
touch(checkpoints[1], first)
assert(
	service:Stage(player) == 2 and #notifications.Calls == 2 and #telemetry.Calls == 2,
	"going back changes nothing"
)
touch(finish, first)
assert(not player:GetAttribute("PlatformerFinished"), "the finish counts only from the last stage")

-- Falling below the kill height dies, and the next character starts stage 2 again.
local _, _, root = character(player)
humanoid = player.Character:FindFirstChildOfClass("Humanoid")
root.Position = vector(0, Config.KillY - 1, 0)
RunService.Heartbeat:Fire(1 / 60)
assert(humanoid.Health == 0, "falling below KillY kills")
local respawned = character(player)
local point = Stages.SpawnPoint(Sample, 2, Config.RespawnHeight) :: { number }
local pivot = respawned.Pivots[1]
assert(#respawned.Pivots == 1, "the respawn is moved once")
assert(pivot.X == point[1] and pivot.Y == point[2] and pivot.Z == point[3], "respawn at the start of stage 2")

-- A hazard kills too, and the stage is kept.
local hurt
respawned, hurt = character(player)
touch(hazard, respawned)
assert(hurt.Health == 0 and service:Stage(player) == 2)

-- The ball moves along its path on the server, every Heartbeat.
local mover = (Sample.Stages[1].Movers :: any)[1]
local before = ball.Position
RunService.Heartbeat:Fire(1)
local moved = ball.Position
local expectedAt = Motion.At(mover.Path, mover.Speed, 1 / 60 + 1)
assert(math.abs(moved.Z - expectedAt[3]) < 1e-6 and math.abs(moved.Z - before.Z) > 1, "the ball moves")
-- A character the ball reaches dies; one outside its radius plus HitReach does not.
local struck, struckHumanoid, struckRoot = character(player)
struckRoot.Position = vector(moved.X + 2 + Config.Mover.HitReach + 0.5, moved.Y, moved.Z)
RunService.Heartbeat:Fire(0)
assert(struckHumanoid.Health == 100, "clear of the ball")
struckRoot.Position = vector(moved.X + 2, moved.Y, moved.Z)
RunService.Heartbeat:Fire(0)
assert(struckHumanoid.Health == 0 and service:Stage(player) == 2, "the ball kills, the stage is kept")

-- The pickup raises the toucher's JumpPower, then it wears off; a stranger's touch boosts no one else.
local boosted, boostedHumanoid = character(player)
local pickup = (Sample.Stages[3].Pickups :: any)[1]
touch(boost, struck)
assert(
	boostedHumanoid.JumpPower == Config.Movement.JumpPower,
	"a dead character's old body is not the player"
)
touch(boost, boosted)
assert(boostedHumanoid.JumpPower == pickup.JumpPower, "the pickup sets JumpPower")
assert(#delayed == 1 and delayed[1].Seconds == pickup.Seconds)
touch(boost, boosted)
delayed[1].Callback()
assert(boostedHumanoid.JumpPower == pickup.JumpPower, "a fresher touch keeps the boost")
delayed[2].Callback()
assert(boostedHumanoid.JumpPower == Config.Movement.JumpPower, "the boost wears off")
respawned = boosted

-- Someone else's touch never moves this player's stage.
local other = H.player(8) :: any
other.CharacterAdded = H.signal()
Players.PlayerAdded:Fire(other)
touch(checkpoints[3], character(other))
assert(service:Stage(other) == 0 and service:Stage(player) == 2)

-- Stage 3, then the finish.
touch(checkpoints[3], respawned)
touch(finish, respawned)
assert(player:GetAttribute("PlatformerFinished") == true and #notifications.Calls == 4)

Players.PlayerRemoving:Fire(player)
assert(service:Stage(player) == 0, "leaving forgets the session")
service:Destroy()
local course = checkpoints[1].Parent
assert(course.ClassName == "Folder" and course.Destroyed, "Destroy removes the built course")

print(
	"PASS platformer service: course built from data, checkpoints, kill height, hazard, respawn at stage start, moving ball, pickup"
)
return true
