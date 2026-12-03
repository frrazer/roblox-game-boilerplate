--!strict

-- Pet followers (docs/features/pets.md): presentation only. PetService decides the team and mirrors it as each
-- player's EquippedPets attribute; this client builds those pets for every player (so everyone sees everyone's
-- pets) and glides them behind their owner every frame with an idle bob. Models are looked up by data
-- (Pets.Config: a Model in ReplicatedStorage[ModelFolder], else a primitive placeholder). Nothing here is saved
-- or sent to the server; followers never collide, touch or block raycasts.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage.Pets.Config)
local Follow = require(ReplicatedStorage.Pets.Follow)
local Rules = require(ReplicatedStorage.Pets.Rules)
local Trove = require(ReplicatedStorage.Packages.Trove)
local UI = require(script.Parent.Parent:WaitForChild("UI"))

type Follower = { Model: Model, Position: Vector3? }
type Owner = { Trove: any, Followers: { Follower } }

local PetController = { Name = "PetController", Dependencies = {} }
local trove = Trove.new()
local owners: { [Player]: Owner } = {}
local folder: Folder? = nil

local function part(
	shape: Enum.PartType,
	size: Vector3,
	colour: Color3,
	offset: CFrame,
	parent: Model
): BasePart
	local made = Instance.new("Part")
	made.Shape = shape
	made.Size = size
	made.Color = colour
	made.Material = Enum.Material.SmoothPlastic
	made.CFrame = offset
	made.Parent = parent
	return made
end

-- A stand-in built from primitives until a rigged model is in ReplicatedStorage[Config.ModelFolder].
local function placeholder(spec: Config.Placeholder): Model
	local model = Instance.new("Model")
	local s = spec.Size
	local shape = if spec.Shape == "Block" then Enum.PartType.Block else Enum.PartType.Ball
	local colour = Color3.fromRGB(spec.Body[1], spec.Body[2], spec.Body[3])
	local body = part(shape, Vector3.new(s, s, s), colour, CFrame.identity, model)
	body.Name = "Body"
	model.PrimaryPart = body
	local eye = Vector3.new(s, s, s) * 0.18
	for _, side in { -1, 1 } do
		local at = CFrame.new(side * s * 0.2, s * 0.12, -s * 0.44)
		part(Enum.PartType.Ball, eye, Color3.new(0.1, 0.07, 0.06), at, model).Name = "Eye"
		if spec.Ears then
			local ear = Vector3.new(s * 0.22, s * 0.34, s * 0.12)
			part(Enum.PartType.Block, ear, colour, CFrame.new(side * s * 0.28, s * 0.52, 0), model).Name =
				"Ear"
		end
	end
	return model
end

local function build(id: string): Model
	local pet = Config.Pets[id]
	local source = ReplicatedStorage:FindFirstChild(Config.ModelFolder)
	local authored = source and source:FindFirstChild(pet.Model)
	local model = if authored and authored:IsA("Model")
		then authored:Clone()
		else placeholder(Config.Placeholders[pet.Model])
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
		end
	end
	model.Name = id
	model:SetAttribute("PetId", id)
	return model
end

local function watch(player: Player)
	local own = Trove.new()
	local owner: Owner = { Trove = own, Followers = {} }
	owners[player] = owner
	local models = own:Extend()
	local function refresh()
		models:Clean()
		table.clear(owner.Followers)
		for index, id in Rules.Decode(player:GetAttribute("EquippedPets"), Config) do
			local model = models:Add(build(id))
			model:SetAttribute("PetOwner", player.UserId)
			model:SetAttribute("PetSlot", index)
			table.insert(owner.Followers, { Model = model, Position = nil })
		end
	end
	own:Connect(player:GetAttributeChangedSignal("EquippedPets"), refresh)
	refresh()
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
			local bob = if reduced then 0 else Follow.Bob(now, index, settings)
			follower.Model:PivotTo(CFrame.new(position + Vector3.new(0, bob, 0)) * CFrame.Angles(0, yaw, 0))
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
