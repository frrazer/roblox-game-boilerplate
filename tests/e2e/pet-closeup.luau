--@ scenario pet-closeup
--@ fresh
-- Nothing static (docs/features/pets.md, Living pets): the starter pet idles and reacts. With the player
-- standing still, the pet's pose is sampled every frame for three seconds (it must bob and sway, and wag its
-- tail when the model has one); then the player jumps with a real input (Humanoid.Jump) and the pet must spin
-- round once and settle facing ahead again. The camera holds a close-up of the pet for the capture. With
-- Reduce motion on, this scenario fails by design. Not yet run live.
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
--@ step Client idle moves, jump reaction spins
do
	local BOB = 0.2 -- studs of vertical travel the idle must cover at least
	local SWAY = math.rad(2) -- roll the idle must cover at least
	local WAG = math.rad(8) -- tail swing, authored models only
	local SPIN = math.rad(90) -- the reaction must turn the pet at least this far from the player's heading
	local SETTLED = math.rad(15)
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
	task.wait(1.5) -- the equip greeting (a hop and a spin) is over

	-- The pet's pose in its owner's heading frame: height above the root, yaw and roll relative to the heading.
	local function pose()
		local _, heading = root.CFrame:ToOrientation()
		local pivot = pet:GetPivot()
		local relative = CFrame.Angles(0, heading, 0):ToObjectSpace(pivot.Rotation)
		local _, yaw, roll = relative:ToEulerAnglesYXZ()
		return pivot.Position.Y - root.Position.Y, yaw, roll
	end
	local body = pet:FindFirstChild("Body")
	local tail = pet:FindFirstChild("Tail")
	local function tailAngle()
		if not (body and tail and body:IsA("BasePart") and tail:IsA("BasePart")) then
			return nil
		end
		local look = body.CFrame:VectorToObjectSpace(tail.CFrame.LookVector)
		return math.atan2(look.X, -look.Z)
	end

	-- Idle: three seconds standing still.
	local low, high, rollLow, rollHigh = math.huge, -math.huge, math.huge, -math.huge
	local wagLow, wagHigh = math.huge, -math.huge
	local started = os.clock()
	while os.clock() - started < 3 do
		local height, _, roll = pose()
		low, high = math.min(low, height), math.max(high, height)
		rollLow, rollHigh = math.min(rollLow, roll), math.max(rollHigh, roll)
		local angle = tailAngle()
		if angle then
			wagLow, wagHigh = math.min(wagLow, angle), math.max(wagHigh, angle)
		end
		task.wait()
	end
	H.check(high - low >= BOB, `the idle pet only moved {high - low} studs up and down (Reduce motion on?)`)
	H.check(rollHigh - rollLow >= SWAY, `the idle pet only swayed {math.deg(rollHigh - rollLow)} degrees`)
	local wag = if tail then wagHigh - wagLow else nil
	if wag then
		H.check(wag >= WAG, `the tail only wagged {math.deg(wag)} degrees`)
	end

	-- Reaction: a real jump; the pet spins away from the heading and comes back to it.
	humanoid.Jump = true
	local widest = 0
	started = os.clock()
	while os.clock() - started < 1.5 do
		local _, yaw = pose()
		widest = math.max(widest, math.abs(yaw))
		task.wait()
	end
	H.check(widest >= SPIN, `the pet turned only {math.deg(widest)} degrees when its owner jumped`)
	H.waitFor("the player to land", 5, function()
		return humanoid.FloorMaterial ~= Enum.Material.Air
	end)
	task.wait(0.5)
	local _, settled = pose()
	H.check(
		math.abs(settled) <= SETTLED,
		`the pet still faces {math.deg(settled)} degrees off after the reaction`
	)

	-- Close-up for the capture: beside and in front of the pet, clear of the player.
	local _, heading = root.CFrame:ToOrientation()
	local at = pet:GetPivot().Position
	local frame = CFrame.new(at) * CFrame.Angles(0, heading, 0)
	H.holdCamera(CFrame.lookAt(frame:PointToWorldSpace(Vector3.new(3.2, 1.4, -2.6)), at))
	task.wait(0.3)
	H.closeDaily()
	return {
		pet = pet.Name,
		authored = body ~= nil and body:IsA("MeshPart"),
		idleBob = high - low,
		idleSwayDegrees = math.deg(rollHigh - rollLow),
		tailWagDegrees = if wag then math.deg(wag) else "no tail (placeholder)",
		reactionSpinDegrees = math.deg(widest),
	}
end
--@ capture pet-closeup
--@ step Client release the camera
do
	H.releaseCamera()
	return "camera released"
end
