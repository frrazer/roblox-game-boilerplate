--@ scenario pet-follow
--@ fresh
-- An equipped pet follows its player (PetController, docs/features/pets.md). The starter pet is equipped on a
-- fresh join. Standing still, the follower bobs in place near the player; then the character walks a square with
-- player inputs only (Humanoid:Move in a render step right after the PlayerModule's, as a stick does) and the pet
-- must stay close every frame, glide without jumps and travel with the player.
--@ step Server team equipped
do
	local player = H.player()
	H.character()
	local team = H.waitFor("an equipped pet (EquippedPets)", 30, function()
		local value = player:GetAttribute("EquippedPets")
		return type(value) == "string" and value ~= "" and value
	end)
	return `EquippedPets "{team}"`
end
--@ step Client follow while walking
do
	local NEAR = 10 -- studs, horizontal: slot distance plus the glide's lag at walk speed
	local STEP = 3 -- studs per frame: anything more is a jump, not a glide
	local player = H.player()
	local character = H.character()
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local pet = H.waitFor("this player's follower in workspace.PetFollowers", 15, function()
		local folder = workspace:FindFirstChild("PetFollowers")
		for _, model in if folder then folder:GetChildren() else {} do
			if model:IsA("Model") and model:GetAttribute("PetOwner") == player.UserId then
				return model
			end
		end
		return nil
	end)
	local function flat(vector)
		return Vector3.new(vector.X, 0, vector.Z)
	end
	local function gap()
		return flat(pet:GetPivot().Position - root.Position).Magnitude
	end

	-- Idle: near the player and bobbing.
	local low, high = math.huge, -math.huge
	local started = os.clock()
	while os.clock() - started < 2 do
		local y = pet:GetPivot().Position.Y
		low, high = math.min(low, y), math.max(high, y)
		H.check(gap() <= NEAR, `idle pet {gap()} studs away`)
		task.wait()
	end
	local bob = high - low

	-- Walk a square with stick inputs; sample every frame.
	local legs = { Vector3.new(1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(-1, 0, 0), Vector3.new(0, 0, -1) }
	local direction = Vector3.zero
	game:GetService("RunService")
		:BindToRenderStep("QA_PetWalk", Enum.RenderPriority.Input.Value + 1, function()
			humanoid:Move(direction, false)
		end)
	local worst, biggestStep, walked, petTravel = 0, 0, 0, 0
	local ok, problem = pcall(function()
		local lastRoot, lastPet = root.Position, pet:GetPivot().Position
		for _, leg in legs do
			direction = leg
			local legStart = os.clock()
			while os.clock() - legStart < 1.5 do
				task.wait()
				local now, petAt = root.Position, pet:GetPivot().Position
				walked += flat(now - lastRoot).Magnitude
				local moved = flat(petAt - lastPet).Magnitude
				petTravel += moved
				biggestStep = math.max(biggestStep, moved)
				worst = math.max(worst, gap())
				lastRoot, lastPet = now, petAt
			end
		end
	end)
	direction = Vector3.zero
	game:GetService("RunService"):UnbindFromRenderStep("QA_PetWalk")
	H.check(ok, tostring(problem))
	H.check(walked > 30, `the character only walked {walked} studs: inputs not applied`)
	H.check(worst <= NEAR, `the pet fell {worst} studs behind (limit {NEAR})`)
	H.check(biggestStep <= STEP, `the pet jumped {biggestStep} studs in one frame`)
	H.check(petTravel > walked * 0.6, `the pet travelled {petTravel} studs for {walked} walked`)
	H.check(pet.Parent and pet.Parent.Name == "PetFollowers", "the follower left workspace.PetFollowers")
	H.check(bob > 0.2, `idle bob only {bob} studs (Reduce motion on?)`)
	task.wait(1) -- the pet settles behind the stopped player for the capture
	H.closeMenus()
	local body, tail = pet:FindFirstChild("Body"), pet:FindFirstChild("Tail")
	local forwardDot
	if body and tail and body:IsA("MeshPart") and tail:IsA("MeshPart") then
		local forward = flat(body.Position - tail.Position).Unit
		forwardDot = forward:Dot(flat(root.CFrame.LookVector).Unit)
		H.check(forwardDot > 0.9, `the authored pet faces away from the walking direction (dot {forwardDot})`)
	end
	-- Frame both silhouettes from the side so the player's and the pet's heading can be compared.
	local centre = (pet:GetPivot().Position + root.Position) / 2
	local eye = centre + root.CFrame.RightVector * 10 + root.CFrame.LookVector * 3 + Vector3.yAxis * 3
	H.holdCamera(CFrame.lookAt(eye, centre))
	task.wait(0.2)
	return {
		forwardDot = forwardDot,
		pet = pet.Name,
		idleBob = bob,
		walked = walked,
		petTravel = petTravel,
		worstGap = worst,
		biggestStep = biggestStep,
	}
end
--@ capture follow
--@ step Client release the camera
do
	H.releaseCamera()
	return "camera released"
end
