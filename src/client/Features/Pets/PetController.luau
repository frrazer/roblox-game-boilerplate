--!strict

-- Pet followers (docs/features/pets.md): presentation only. PetService decides the team and mirrors it as each
-- player's EquippedPets attribute; this client builds those pets for every player (so everyone sees everyone's
-- pets) and glides them behind their owner every frame. Nothing is static (Pets.Living): each pet plays its
-- idle motion (bob, sway, tail wag) and reacts with a hop and a spin when it is equipped and when its owner
-- jumps; Reduce motion turns both off. Their bodies come from Body.luau. Nothing here is
-- saved or sent to the server; followers never collide, touch or block raycasts.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage.Features.Pets.Config)
local Follow = require(ReplicatedStorage.Features.Pets.Follow)
local Living = require(ReplicatedStorage.Features.Pets.Living)
local Rules = require(ReplicatedStorage.Features.Pets.Rules)
local Trove = require(ReplicatedStorage.Packages.Trove)
local Body = require(script.Parent.Body)
local UI = require(script.Parent.Parent.Parent.UI)

type Wag = { Part: BasePart, Rest: CFrame, Pivot: CFrame }
type Follower = { Model: Model, Motion: Config.Motion, Position: Vector3?, Reacted: number?, Wag: Wag? }
type Owner = { Trove: any, Followers: { Follower } }

local PetController = { Name = "PetController", Dependencies = {} }
local trove = Trove.new()
local owners: { [Player]: Owner } = {}
local folder: Folder? = nil

-- The wagging part (a tail) and its rest pose, when the model has one with a Pivot attachment.
local function wagOf(model: Model, motion: Config.Motion): Wag?
	local idle = motion.Idle
	local part = idle and model:FindFirstChild(idle.WagPart)
	local pivot = part and part:FindFirstChild("Pivot")
	if part and part:IsA("BasePart") and pivot and pivot:IsA("Attachment") then
		return { Part = part, Rest = model:GetPivot():ToObjectSpace(part.CFrame), Pivot = pivot.CFrame }
	end
	return nil
end

local function react(owner: Owner)
	local now = os.clock()
	for _, follower in owner.Followers do
		follower.Reacted = now
	end
end

local function watch(player: Player)
	local own = Trove.new()
	local owner: Owner = { Trove = own, Followers = {} }
	owners[player] = owner
	local models = own:Extend()
	local function refresh()
		-- The pets already shown, per id: a copy that stays keeps its glide and any reaction under way.
		local before: { [string]: { Follower } } = {}
		for _, follower in owner.Followers do
			local id = follower.Model.Name
			before[id] = before[id] or {}
			table.insert(before[id], follower)
		end
		models:Clean()
		table.clear(owner.Followers)
		for index, id in Rules.Decode(player:GetAttribute("EquippedPets"), Config) do
			local model = models:Add(Body.Build(id))
			model:SetAttribute("PetOwner", player.UserId)
			model:SetAttribute("PetSlot", index)
			local motion = Config.Motion[Config.Pets[id].Model] or {}
			-- A copy that was not shown before was just equipped: it greets its owner.
			local previous = before[id] and table.remove(before[id], 1)
			table.insert(owner.Followers, {
				Model = model,
				Motion = motion,
				Position = previous and previous.Position,
				Reacted = if previous then previous.Reacted else os.clock(),
				Wag = wagOf(model, motion),
			})
		end
	end
	local body = own:Extend()
	local function character(model: Model?)
		body:Clean()
		local humanoid = model and model:WaitForChild("Humanoid", 10)
		-- The wait yields: the owner may have left (trove destroyed) or respawned meanwhile.
		if owners[player] ~= owner or player.Character ~= model then
			return
		end
		if humanoid and humanoid:IsA("Humanoid") then
			body:Connect(
				humanoid.StateChanged,
				function(_old: Enum.HumanoidStateType, new: Enum.HumanoidStateType)
					if new == Enum.HumanoidStateType.Jumping then
						react(owner)
					end
				end
			)
		end
	end
	own:Connect(player:GetAttributeChangedSignal("EquippedPets"), refresh)
	own:Connect(player.CharacterAdded, character)
	refresh()
	own:Add(task.spawn(character, player.Character))
end

local function unwatch(player: Player)
	local owner = owners[player]
	owners[player] = nil
	if owner then
		owner.Trove:Destroy()
	end
end

local function step(dt: number)
	local settings = Config.Follow
	local now = os.clock()
	local reduced = UI.Motion.IsReduced()
	local alpha = Follow.Alpha(dt, settings.Smoothing)
	for player, owner in owners do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local yaw, facing = 0, nil
		if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
			local _, heading = root.CFrame:ToOrientation()
			yaw = heading
			facing = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)
		end
		for index, follower in owner.Followers do
			if not facing then
				-- Dead or not spawned: hide until the owner is back, then appear at the slot.
				follower.Model.Parent = nil
				follower.Position = nil
				continue
			end
			local x, z = Follow.Slot(index, #owner.Followers, settings)
			local target = (facing * CFrame.new(x, settings.Height, z)).Position
			local last = follower.Position
			local position: Vector3 = if last and not Follow.Snap((target - last).Magnitude, settings)
				then last:Lerp(target, alpha)
				else target
			follower.Position = position
			local bob, sway, wag, hop, spin = 0, 0, 0, 0, 0
			local idle, reaction = follower.Motion.Idle, follower.Motion.React
			if reduced then
				follower.Reacted = nil
			else
				if idle then
					bob, sway, wag = Living.Idle(now, index, idle)
				end
				if reaction and follower.Reacted then
					local done: boolean
					hop, spin, done = Living.React(now - follower.Reacted, reaction)
					if done then
						follower.Reacted = nil
					end
				end
			end
			local pose = CFrame.new(position + Vector3.new(0, bob + hop, 0))
				* CFrame.Angles(0, yaw + spin, 0)
				* CFrame.Angles(0, 0, sway)
			follower.Model:PivotTo(pose)
			local tail = follower.Wag
			if tail then
				tail.Part.CFrame = pose
					* tail.Rest
					* tail.Pivot
					* CFrame.Angles(0, wag, 0)
					* tail.Pivot:Inverse()
			end
			if follower.Model.Parent ~= folder then
				follower.Model.Parent = folder
			end
		end
	end
end

function PetController.Init(_self: any, _registry: { [string]: any }) end

function PetController.Start(_self: any)
	local made = trove:Add(Instance.new("Folder"))
	made.Name = "PetFollowers"
	made.Parent = workspace
	folder = made
	trove:Connect(Players.PlayerAdded, watch)
	trove:Connect(Players.PlayerRemoving, unwatch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	trove:Connect(RunService.RenderStepped, step)
end

function PetController.Destroy(_self: any)
	for player in owners do
		unwatch(player)
	end
	trove:Clean()
	folder = nil
end

return PetController
