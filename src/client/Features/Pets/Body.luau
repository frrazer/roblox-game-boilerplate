--!strict

-- A pet's body, for the followers (PetController) and the inventory (Page): looked up by data (Pets.Config: a Model in
-- ReplicatedStorage.Features.Pets[ModelFolder] whose meshes are uploaded, else a primitive placeholder).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Features.Pets.Config)
local UI = require(script.Parent.Parent.Parent.UI)

local Body = {}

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

-- A stand-in built from primitives until the pet's model is in ReplicatedStorage.Features.Pets[Config.ModelFolder]. A Ball
-- placeholder reads as a little animal facing -Z (body, head with eyes, muzzle and nose, ears, four legs and a
-- wagging Tail with its Pivot); a Block one is a cube with a face. ponytail: primitives only, the CC0 mesh
-- replaces it once uploaded.
local function placeholder(spec: Config.Placeholder): Model
	local model = Instance.new("Model")
	local s = spec.Size
	local colour = Color3.fromRGB(spec.Body[1], spec.Body[2], spec.Body[3])
	local world = UI.Theme.World
	local function add(name: string, shape: Enum.PartType, size: Vector3, at: CFrame, tint: Color3?): BasePart
		local made = part(shape, size * s, tint or colour, at, model)
		made.Name = name
		return made
	end
	local ball, block = Enum.PartType.Ball, Enum.PartType.Block
	if spec.Shape == "Block" then
		model.PrimaryPart = add("Body", block, Vector3.one, CFrame.identity)
		for _, side in { -1, 1 } do
			add(
				"Eye",
				ball,
				Vector3.one * 0.18,
				CFrame.new(side * s * 0.2, s * 0.12, -s * 0.46),
				world.PetEye
			)
		end
		return model
	end
	model.PrimaryPart = add("Body", ball, Vector3.one * 0.85, CFrame.identity)
	local head = CFrame.new(0, s * 0.42, -s * 0.42)
	add("Head", ball, Vector3.one * 0.7, head)
	add(
		"Muzzle",
		ball,
		Vector3.one * 0.3,
		head * CFrame.new(0, -s * 0.08, -s * 0.28),
		UI.Theme.World.PetMuzzle
	)
	add("Nose", ball, Vector3.one * 0.1, head * CFrame.new(0, -s * 0.02, -s * 0.43), world.PetEye)
	for _, side in { -1, 1 } do
		add(
			"Eye",
			ball,
			Vector3.one * 0.13,
			head * CFrame.new(side * s * 0.15, s * 0.08, -s * 0.29),
			world.PetEye
		)
		if spec.Ears then
			local ear = head
				* CFrame.new(side * s * 0.2, s * 0.33, 0)
				* CFrame.Angles(0, 0, -side * math.rad(15))
			add("Ear", block, Vector3.new(0.18, 0.3, 0.08), ear)
		end
		for _, z in { -0.2, 0.22 } do
			add("Leg", block, Vector3.new(0.2, 0.28, 0.2), CFrame.new(side * s * 0.22, -s * 0.38, s * z))
		end
	end
	local tail = add(
		"Tail",
		block,
		Vector3.new(0.1, 0.1, 0.36),
		CFrame.new(0, s * 0.18, s * 0.5) * CFrame.Angles(math.rad(35), 0, 0)
	)
	local pivot = Instance.new("Attachment")
	pivot.Name = "Pivot"
	pivot.CFrame = CFrame.new(0, 0, -s * 0.18)
	pivot.Parent = tail
	return model
end

-- A file-backed model is used once every mesh in it is uploaded: its MeshId is empty until then.
local function uploaded(model: Instance): boolean
	if not model:IsA("Model") then
		return false
	end
	for _, item in model:GetDescendants() do
		if item:IsA("MeshPart") and item.MeshId == "" then
			return false
		end
	end
	return true
end

-- A new body for a pet of Pets.Config: anchored, facing -Z, never in the way.
function Body.Build(id: string): Model
	local pet = Config.Pets[id]
	local source = ReplicatedStorage.Features.Pets:FindFirstChild(Config.ModelFolder)
	local authored = source and source:FindFirstChild(pet.Model)
	local model = if authored and uploaded(authored)
		then (authored :: Model):Clone()
		else placeholder(Config.Placeholders[pet.Model])
	if not model.PrimaryPart then
		-- Authored geometry faces -Z. A model without a PrimaryPart can inherit its rotated mesh frame as the pivot.
		model.WorldPivot = CFrame.new(model:GetPivot().Position)
	end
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

return Body
