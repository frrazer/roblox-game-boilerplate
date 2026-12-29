--!strict
-- Platformer genre module, server side (docs/features/platformer.md): builds the course's Greybox from
-- level data, advances each player's stage at its checkpoint, kills on hazards and below KillY, and
-- respawns every new character at the start of its current stage. The stage is per session and exposed
-- as the PlatformerStage player attribute (0 = not started: Roblox's own spawn is kept). It also moves the
-- level's moving parts (they kill on touch) and applies pickups (JumpPower for a while) on touch.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Config = require(ReplicatedStorage.Features.Platformer.Config)
local Stages = require(ReplicatedStorage.Features.Platformer.Stages)
local Reach = require(ReplicatedStorage.Features.Platformer.Reach)
local Motion = require(ReplicatedStorage.Features.Platformer.Motion)
local Level = require(ReplicatedStorage.Features.Platformer.Levels.Sample)
local Greybox = require(script.Greybox)

-- Depends on core services only one way: the core never names the platformer, so deleting it is safe.
local PlatformerService =
	{ Name = "PlatformerService", Dependencies = { "NotificationService", "TelemetryService" } }
local services: { [string]: any } = {}
local trove = Trove.new()
local stages: { [Player]: number } = {}
-- Per-player connections live outside the Trove so it does not grow for the whole server lifetime.
local characterAdded: { [Player]: RBXScriptConnection } = {}
-- The latest pickup applied to each humanoid; an older pickup's expiry leaves a newer one in place.
local boosts: { [Humanoid]: number } = setmetatable({}, { __mode = "k" }) :: any
local boostCount = 0

local function playerFrom(hit: BasePart): Player?
	local model = hit.Parent
	return if model then Players:GetPlayerFromCharacter(model) else nil
end

local function humanoidOf(character: Model): Humanoid?
	return character:FindFirstChildOfClass("Humanoid")
end

local function kill(character: Model?)
	local humanoid = character and humanoidOf(character)
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = 0
	end
end

function PlatformerService.Stage(_self: any, player: Player): number
	return stages[player] or 0
end

-- The player touched the start pad of stage `stage`.
function PlatformerService.Checkpoint(_self: any, player: Player, stage: number)
	local current = stages[player]
	if current == nil then
		return
	end
	local reached = Stages.Reached(current, stage, #Level.Stages)
	if reached ~= current then
		stages[player] = reached
		player:SetAttribute("PlatformerStage", reached)
		services.NotificationService:Send(player, `Stage {reached} of {#Level.Stages}`, "Good")
		services.TelemetryService:StageReached(player, reached, Level.Name)
	end
end

function PlatformerService.Finish(_self: any, player: Player)
	if stages[player] == #Level.Stages and not player:GetAttribute("PlatformerFinished") then
		player:SetAttribute("PlatformerFinished", true)
		services.NotificationService:Send(player, "Course complete!", "Win")
	end
end

-- The player's character touched `pickup`: its JumpPower for pickup.Seconds, then the base jump again.
function PlatformerService.Pickup(_self: any, player: Player, pickup: Reach.Pickup)
	local character = player.Character
	local humanoid = character and humanoidOf(character)
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	boostCount += 1
	local token = boostCount
	boosts[humanoid] = token
	humanoid.JumpPower = pickup.JumpPower
	task.delay(pickup.Seconds, function()
		if boosts[humanoid] == token then
			boosts[humanoid] = nil
			humanoid.JumpPower = Config.Movement.JumpPower
		end
	end)
end

local function spawned(player: Player, character: Model)
	local humanoid = humanoidOf(character)
	if humanoid then
		-- The offline jump check proves the course for exactly this jump.
		humanoid.UseJumpPower = true
		humanoid.JumpPower = Config.Movement.JumpPower
	end
	local point = Stages.SpawnPoint(Level, stages[player] or 0, Config.RespawnHeight)
	if point then
		character:PivotTo(CFrame.new(point[1], point[2], point[3]))
	end
end

local function added(player: Player)
	stages[player] = 0
	player:SetAttribute("PlatformerStage", 0)
	characterAdded[player] = player.CharacterAdded:Connect(function(character: Model)
		-- Deferred so Roblox has placed the character at its spawn first.
		task.defer(spawned, player, character)
	end)
	if player.Character then
		task.defer(spawned, player, player.Character)
	end
end

function PlatformerService.Init(_self: any, registry: { [string]: any })
	services = registry
end

function PlatformerService.Start(_self: any)
	local course = Greybox.Build(Level, workspace, Reach.Parts(Level, Config.Movement))
	trove:Add(course.Folder)
	for stage, pad in course.Checkpoints do
		trove:Connect(pad.Touched, function(hit: BasePart)
			local player = playerFrom(hit)
			if player then
				PlatformerService:Checkpoint(player, stage)
			end
		end)
	end
	local finish = course.Finish
	if finish then
		trove:Connect(finish.Touched, function(hit: BasePart)
			local player = playerFrom(hit)
			if player then
				PlatformerService:Finish(player)
			end
		end)
	end
	for _, hazard in course.Hazards do
		trove:Connect(hazard.Touched, function(hit: BasePart)
			if playerFrom(hit) then
				kill(hit.Parent :: Model)
			end
		end)
	end
	for _, entry in course.Pickups do
		trove:Connect(entry.Part.Touched, function(hit: BasePart)
			local player = playerFrom(hit)
			if player and hit.Parent == player.Character then
				PlatformerService:Pickup(player, entry.Pickup)
			end
		end)
	end
	local elapsed = 0
	trove:Connect(RunService.Heartbeat, function(dt: number)
		elapsed += dt
		local balls = {}
		for _, entry in course.Movers do
			local mover = entry.Mover
			local point = Motion.At(mover.Path, mover.Speed, elapsed)
			entry.Part.Position = Vector3.new(point[1], point[2], point[3])
			table.insert(
				balls,
				{ Point = point, Diameter = math.max(mover.Size[1], mover.Size[2], mover.Size[3]) }
			)
		end
		for player in stages do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and root.Position.Y < Config.KillY then
				kill(character)
			elseif root then
				-- Anchored parts moved by the server do not reliably fire Touched: test the distance too.
				local at = { root.Position.X, root.Position.Y, root.Position.Z }
				for _, ball in balls do
					if Motion.Hits(ball.Point, ball.Diameter, at, Config.Mover.HitReach) then
						kill(character)
						break
					end
				end
			end
		end
	end)
	trove:Connect(Players.PlayerAdded, added)
	trove:Connect(Players.PlayerRemoving, function(player: Player)
		stages[player] = nil
		local connection = characterAdded[player]
		if connection then
			connection:Disconnect()
			characterAdded[player] = nil
		end
	end)
	for _, player in Players:GetPlayers() do
		added(player)
	end
end

function PlatformerService.Destroy(_self: any)
	trove:Destroy()
	for _, connection in characterAdded do
		connection:Disconnect()
	end
	table.clear(characterAdded)
	table.clear(stages)
	table.clear(boosts)
end

return PlatformerService
