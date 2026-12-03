-- Prepended to every scenario step by scripts/studio-test.mjs (not a scenario). Runs in plugin context inside
-- the step's datamodel; game modules required here are fresh copies, so only require pure config/rules.
local H = {}
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
H.Players, H.RunService, H.ReplicatedStorage = Players, RunService, ReplicatedStorage

function H.check(condition, message)
	if not condition then
		error(message, 2)
	end
	return condition
end

function H.waitFor(label, timeout, fn)
	local started = os.clock()
	local last
	while os.clock() - started < timeout do
		local ok, value = pcall(fn)
		if ok and value then
			return value
		end
		last = value
		task.wait(0.1)
	end
	error(`timeout after {timeout}s: {label} (last: {tostring(last)})`, 2)
end

-- True when the GuiObject and every GuiObject ancestor are Visible.
function H.shown(object)
	while object and object:IsA("GuiObject") do
		if not object.Visible then
			return false
		end
		object = object.Parent
	end
	return true
end

function H.isClient()
	return Players.LocalPlayer ~= nil
end

function H.player()
	if H.isClient() then
		return Players.LocalPlayer
	end
	return H.waitFor("a player", 30, function()
		return Players:GetPlayers()[1]
	end)
end

function H.character()
	local player = H.player()
	return H.waitFor("character", 30, function()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		return humanoid and humanoid.Health > 0 and character:FindFirstChild("HumanoidRootPart") and character
	end)
end

-- Every console line of this datamodel so far, joined with newlines.
function H.log()
	local text = {}
	for _, entry in game:GetService("LogService"):GetLogHistory() do
		table.insert(text, entry.message)
	end
	return table.concat(text, "\n")
end

function H.config(name)
	return require(ReplicatedStorage.Config[name])
end

-- Client: hold the camera at a CFrame for captures. Never change CameraType: Studio's assistant resets it after
-- every execute_luau. A render step after the camera scripts overrides the CFrame instead.
function H.holdCamera(cframe)
	RunService:UnbindFromRenderStep("QA_Camera")
	RunService:BindToRenderStep("QA_Camera", Enum.RenderPriority.Camera.Value + 1, function()
		workspace.CurrentCamera.CFrame = cframe
	end)
	task.wait()
end

function H.releaseCamera()
	RunService:UnbindFromRenderStep("QA_Camera")
end

-- The run's device profile under `--@ device`/`--@ devices` (qa/devices.json plus the resolved preset):
-- { profile, label, name, width?, height?, viewport, touch, notch }. The runner sets it after this file; nil otherwise.
H.device = nil :: any

-- Client: the touch controls' Jump button once Roblox's TouchGui shows it, or nil.
function H.touchJump()
	local touchGui = H.player().PlayerGui:FindFirstChild("TouchGui")
	local jump = touchGui and touchGui:FindFirstChild("JumpButton", true)
	return jump and touchGui.Enabled and H.shown(jump) and jump or nil
end

-- Client: the touch controls shown on screen now (Jump button and thumbstick), for overlap checks; empty
-- without touch.
function H.touchControls()
	local controls = {}
	local touchGui = H.player().PlayerGui:FindFirstChild("TouchGui")
	if touchGui and touchGui.Enabled then
		for _, name in { "JumpButton", "DynamicThumbstickFrame", "ThumbstickFrame" } do
			local control = touchGui:FindFirstChild(name, true)
			if control and control:IsA("GuiObject") and H.shown(control) then
				table.insert(controls, control)
			end
		end
	end
	return controls
end

-- Client: a tap where a player's finger or mouse would land: the centre of the GuiObject, in screen pixels.
function H.tap(button)
	local inset = game:GetService("GuiService"):GetGuiInset()
	local at, size = button.AbsolutePosition, button.AbsoluteSize
	local x, y = at.X + size.X / 2 + inset.X, at.Y + size.Y / 2 + inset.Y
	local input = game:GetService("VirtualInputManager")
	input:SendMouseButtonEvent(x, y, 0, true, game, 0)
	task.wait(0.05)
	input:SendMouseButtonEvent(x, y, 0, false, game, 0)
end

-- Client: the device safe-area insets in pixels (left, top, right, bottom), from a full-screen ScreenGui and a
-- DeviceSafeInsets one. All zero on a screen without a notch or home indicator.
function H.safeInsets()
	local gui = H.player().PlayerGui
	local function rect(insets)
		local screen = Instance.new("ScreenGui")
		screen.Name = "QA_Insets"
		screen.IgnoreGuiInset = true
		screen.ScreenInsets = insets
		screen.Parent = gui
		task.wait()
		task.wait()
		local position, size = screen.AbsolutePosition, screen.AbsoluteSize
		screen:Destroy()
		return position, size
	end
	local fullAt, fullSize = rect(Enum.ScreenInsets.None)
	local safeAt, safeSize = rect(Enum.ScreenInsets.DeviceSafeInsets)
	local left, top = safeAt.X - fullAt.X, safeAt.Y - fullAt.Y
	return {
		left = left,
		top = top,
		right = (fullAt.X + fullSize.X) - (safeAt.X + safeSize.X),
		bottom = (fullAt.Y + fullSize.Y) - (safeAt.Y + safeSize.Y),
	}
end

-- feature: platformer
-- === Platformer course fixture (ticket 18): moves a Greybox platform, never a character. The out-of-reach
-- variant (tests/e2e/stage-play-out-of-reach.luau) uses it. Server only.
function H.moveCoursePlatform(name, offset)
	local course = H.waitFor("Platformer course", 15, function()
		return workspace:FindFirstChild("Platformer")
	end)
	local platform = H.check(course:FindFirstChild(name), `no course platform {name}`)
	platform.Position += Vector3.new(offset[1], offset[2], offset[3])
	return `{name} now at {tostring(platform.Position)}`
end

-- === Platformer Tester driver (ticket 18). Player inputs only: Humanoid:Move and Humanoid.Jump, written in a
-- render step right after the PlayerModule's, the way a stick and the jump button do. The character is never
-- placed, pushed or sent to a stage: tests/platformer-tester.luau fails the build if this section or a
-- stage-play scenario names a teleport, a CFrame or pivot write, a velocity, or a stage attribute.
-- Ticket 19: it also samples each stage's moving parts (frozen = refusal), walks onto pickups and checks their
-- effect on the humanoid (none = refusal), times each stage, and H.testerRun adds the rhythm report.

-- Pure Platformer modules (fresh copies) and the sample level.
function H.platformer()
	local folder = ReplicatedStorage:WaitForChild("Platformer", 15)
	return {
		Config = require(folder.Config),
		Reach = require(folder.Reach),
		Route = require(folder.Route),
		Rhythm = require(folder.Rhythm),
		Level = require(folder.Levels.Sample),
	}
end

-- Server: the character's walk speed for a Tester run, the property InventoryService sets for SpeedBoots.
function H.setTesterSpeed(speed)
	local character = H.character()
	task.wait(1) -- after the spawn handlers (PlatformerService JumpPower, InventoryService WalkSpeed)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	humanoid.WalkSpeed = speed
	return `WalkSpeed {speed}, JumpPower {humanoid.JumpPower}`
end

-- Client: plays the course at `speed` with player inputs and returns Route.Judge's verdict (never errors on a
-- refused stage; H.testerRun does).
function H.playCourse(speed)
	local P = H.platformer()
	local Route, tester = P.Route, P.Config.Tester
	local report = P.Reach.Check(P.Level, Route.AtSpeed(P.Config.Movement, speed), P.Config.Comfort)
	local plan = Route.Plan(P.Level, report, tester, speed)
	local player = H.player()
	-- Static hazards and the moving parts' swept paths: a death inside one is designed.
	local hazards = plan.Hazards
	local course = H.waitFor("Platformer course", 15, function()
		return workspace:FindFirstChild("Platformer")
	end)
	local input = { direction = Vector3.zero, jump = false }
	local state = { died = nil, hazard = nil, hazardAt = 0 }
	local connections = {}
	local deathConnection

	local function body()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		return character, humanoid, root
	end
	local function watchDeath()
		if deathConnection then
			deathConnection:Disconnect()
		end
		local _, humanoid, root = body()
		state.died = nil
		deathConnection = humanoid.Died:Connect(function()
			local at = root.Position
			local touched = if os.clock() - state.hazardAt < 1 then state.hazard else nil
			state.died = Route.DeathCause({ at.X, at.Y, at.Z }, hazards, touched, P.Config.KillY)
		end)
	end
	for _, part in course:GetChildren() do
		if part:IsA("BasePart") and part:GetAttribute("PlatformerHazard") then
			table.insert(
				connections,
				part.Touched:Connect(function(hit)
					local character = player.Character
					if character and hit:IsDescendantOf(character) then
						state.hazard, state.hazardAt = part.Name, os.clock()
					end
				end)
			)
		end
	end

	-- Stick direction toward a point, slowing within `ease` studs like a partly pushed stick.
	local function steer(root, point, ease, floor)
		local offset = Vector3.new(point[1] - root.Position.X, 0, point[3] - root.Position.Z)
		local distance = offset.Magnitude
		if distance < 0.05 then
			input.direction = Vector3.zero
		else
			input.direction = offset.Unit * math.clamp(distance / ease, floor, 1)
		end
		return distance
	end
	local function onBox(root, box)
		local height = box.Position[2] + box.Size[2] / 2
		return Route.Outside(box, root.Position.X, root.Position.Z, -0.6) == 0
			and root.Position.Y > height
			and root.Position.Y < height + 6
	end
	local function waitAttribute(name, wanted)
		local deadline = os.clock() + 2
		while os.clock() < deadline do
			if player:GetAttribute(name) == wanted then
				return true
			end
			task.wait(0.05)
		end
		return false
	end

	-- One leg: nil when its end platform is reached; otherwise a failure { Kind, Detail } or a death cause.
	local function playLeg(leg, deadline)
		local phase = if leg.Kind == "Jump" then "runup" else "walk"
		local attempts, airborne, best, since = 0, false, math.huge, os.clock()
		local function reset()
			best, since = math.huge, os.clock()
		end
		while true do
			task.wait()
			if state.died then
				return nil, state.died
			end
			local _, humanoid, root = body()
			if not (humanoid and root) then
				return { Kind = "Setup", Detail = "character missing" }
			end
			if os.clock() > deadline then
				return {
					Kind = "Timeout",
					Detail = `stage over {tester.StageSeconds} s, on {leg.Label} ({phase})`,
				}
			end
			local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
			local distance
			if phase == "walk" then
				distance = steer(root, leg.Aim, 1.5, 0.25)
				if grounded and onBox(root, leg.To) and distance <= 1.5 then
					break
				end
				-- A blocked player hops: no progress for half a second while grounded.
				input.jump = grounded and os.clock() - since > 0.5
			elseif phase == "runup" then
				distance = steer(root, leg.RunUp, 1.5, 0.3)
				input.jump = false
				if distance <= 0.75 then
					phase = "run"
					reset()
				end
			elseif phase == "run" then
				distance = steer(root, leg.Aim, 0.1, 1)
				if
					Route.Outside(leg.From, root.Position.X, root.Position.Z, tester.EdgeInset) > 0
					or not grounded
				then
					input.jump = true
					phase, airborne = "air", false
					reset()
				end
			else
				distance = steer(root, leg.Aim, 2, 0.15)
				if not grounded then
					airborne = true
					input.jump = false
				elseif airborne then
					if onBox(root, leg.To) then
						break
					elseif onBox(root, leg.From) then
						attempts += 1
						if attempts >= tester.JumpAttempts then
							return {
								Kind = "MissedJump",
								Detail = `{leg.Label}: landed back {attempts} times`,
							}
						end
						phase = "runup"
						reset()
					else
						local at = root.Position
						return {
							Kind = "OffRoute",
							Detail = string.format(
								"%s: landed at (%.1f, %.1f, %.1f)",
								leg.Label,
								at.X,
								at.Y,
								at.Z
							),
						}
					end
				end
			end
			if distance < best - tester.Progress then
				best, since = distance, os.clock()
			elseif os.clock() - since > tester.StuckSeconds then
				return {
					Kind = "Stuck",
					Detail = `no progress for {tester.StuckSeconds} s on {leg.Label} ({phase})`,
				}
			end
		end
		input.direction, input.jump = Vector3.zero, false
		if leg.Pickup then
			-- Standing on the pickup: its effect must show on the humanoid within PickupSeconds. Compared with the
			-- base jump, not the leg's start: landing on the pad may already have touched it.
			local problem
			local deadline = os.clock() + tester.PickupSeconds
			repeat
				task.wait(0.05)
				local _, humanoid = body()
				local now = if humanoid then humanoid.JumpPower else 0
				problem = Route.PickupCheck(leg.Pickup, P.Config.Movement.JumpPower, now)
			until not problem or os.clock() > deadline
			if problem then
				return { Kind = "NoEffect", Detail = `{problem}, on {leg.Label}` }
			end
		end
		if leg.Finish and not waitAttribute("PlatformerFinished", true) then
			return { Kind = "MissedCheckpoint", Detail = `on {leg.To.Name} but PlatformerFinished never set` }
		elseif leg.Checkpoint and not waitAttribute("PlatformerStage", leg.Checkpoint) then
			return {
				Kind = "MissedCheckpoint",
				Detail = `on {leg.To.Name} but PlatformerStage is {player:GetAttribute("PlatformerStage")}, not {leg.Checkpoint}`,
			}
		end
		return nil
	end

	local function awaitRespawn(entry)
		local pad = P.Level.Stages[entry.Stage].Platforms[1]
		H.waitFor("respawn at the stage start", 20, function()
			local _, humanoid, root = body()
			return humanoid and humanoid.Health > 0 and root and onBox(root, pad)
		end)
		watchDeath()
	end

	local function playStageLegs(entry)
		local deaths = {}
		local deadline = os.clock() + tester.StageSeconds
		local first = 1
		if entry.Stage > 1 and player:GetAttribute("PlatformerStage") ~= entry.Stage then
			return { Kind = "MissedCheckpoint", Detail = `stage {entry.Stage} is not the current stage` }
		end
		while true do
			local failure, death, at
			for index = first, #entry.Legs do
				at = entry.Legs[index]
				failure, death = playLeg(at, deadline)
				if failure or death then
					break
				end
			end
			input.direction, input.jump = Vector3.zero, false
			if death then
				table.insert(deaths, `{death} on {at.Label}`)
				if not Route.Designed(death) then
					return { Kind = "UndesignedDeath", Detail = `{death} on {at.Label}`, Deaths = deaths }
				elseif #deaths > tester.HazardRetries then
					return { Kind = "HazardDeaths", Detail = table.concat(deaths, "; "), Deaths = deaths }
				end
				awaitRespawn(entry)
				-- The respawn is at the stage's start pad: replay from there (the approach is behind it).
				first = 1
				while entry.Legs[first] and entry.Legs[first].Kind == "Approach" do
					first += 1
				end
			elseif failure then
				failure.Deaths = deaths
				return failure
			else
				return { Deaths = deaths }
			end
		end
	end

	-- A stage, timed, with its moving parts sampled every MoverSample seconds while it plays (reads only).
	local function playStage(entry)
		local started = os.clock()
		local samples, nextSample = {}, 0
		for _, name in entry.Movers do
			samples[name] = {}
		end
		local sampler = RunService.Heartbeat:Connect(function()
			if os.clock() < nextSample then
				return
			end
			nextSample = os.clock() + tester.MoverSample
			for _, name in entry.Movers do
				local part = course:FindFirstChild(name)
				if part then
					local at = part.Position
					table.insert(samples[name], { at.X, at.Y, at.Z })
				end
			end
		end)
		local outcome = playStageLegs(entry)
		outcome.Seconds = os.clock() - started
		if #entry.Movers > 0 then
			while os.clock() - started < tester.MoverSeconds do
				task.wait(tester.MoverSample)
			end
		end
		sampler:Disconnect()
		if outcome.Kind == nil then
			for _, name in entry.Movers do
				local problem = Route.MoverCheck(name, samples[name], tester.MoverTravel)
				if problem then
					return {
						Kind = "FrozenMover",
						Detail = problem,
						Deaths = outcome.Deaths,
						Seconds = outcome.Seconds,
					}
				end
			end
		end
		return outcome
	end

	RunService:BindToRenderStep("QA_TesterInput", Enum.RenderPriority.Input.Value + 1, function()
		local _, humanoid = body()
		if humanoid then
			humanoid:Move(input.direction, false)
			humanoid.Jump = input.jump
		end
	end)
	local outcomes = {}
	local current = 1
	local ok, problem = pcall(function()
		H.character()
		local _, humanoid = body()
		H.waitFor(`WalkSpeed {speed}`, 10, function()
			return humanoid.WalkSpeed == speed
		end)
		H.check(
			player:GetAttribute("PlatformerStage") == 0,
			"the course is already started: needs a fresh Play"
		)
		watchDeath()
		for _, entry in plan.Stages do
			current = entry.Stage
			if #entry.Problems > 0 then
				break
			end
			local outcome = playStage(entry)
			outcome.Stage, outcome.Ok = entry.Stage, outcome.Kind == nil
			table.insert(outcomes, outcome)
			if not outcome.Ok then
				break
			end
		end
	end)
	RunService:UnbindFromRenderStep("QA_TesterInput")
	for _, connection in connections do
		connection:Disconnect()
	end
	if deathConnection then
		deathConnection:Disconnect()
	end
	if not ok then
		table.insert(outcomes, { Stage = current, Ok = false, Kind = "Setup", Detail = tostring(problem) })
	end
	return Route.Judge(plan, outcomes, true)
end

-- The rhythm report (Rhythm.luau) of the sample at both Tester speeds, from level data.
function H.rhythmReport()
	local P = H.platformer()
	local runs = {}
	for _, name in { "Slow", "Fast" } do
		local speed = P.Config.Tester.Speeds[name]
		local report = P.Reach.Check(P.Level, P.Route.AtSpeed(P.Config.Movement, speed), P.Config.Comfort)
		local plan = P.Route.Plan(P.Level, report, P.Config.Tester, speed)
		table.insert(runs, { Name = name, Speed = speed, Plan = plan, Report = report })
	end
	return P.Rhythm.Report(P.Level, runs, P.Config.Movement, P.Config.Rhythm)
end

-- Client: H.playCourse, failing the step with every stage line when the Tester refuses the course.
function H.testerRun(speed)
	local verdict = H.playCourse(speed)
	if not verdict.Ok then
		error(table.concat(verdict.Lines, " | "), 2)
	end
	local rhythm = H.rhythmReport()
	return {
		stages = verdict.Stages,
		ownerTestNeeded = verdict.OwnerTests,
		lines = verdict.Lines,
		rhythm = rhythm.Lines,
		rhythmAlerts = rhythm.Alerts,
	}
end
-- === end Platformer Tester driver

-- === Platformer mechanics fixtures (ticket 19): change a course part, never a character. Server only. The
-- failing variants tests/e2e/stage-play-frozen-mover.luau and stage-play-no-effect-pickup.luau use them.

-- Swaps the moving part the server drives for a still copy of it (the driven one waits in ServerStorage).
function H.freezeCourseMover(name, frozen)
	local course = H.waitFor("Platformer course", 15, function()
		return workspace:FindFirstChild("Platformer")
	end)
	local storage = game:GetService("ServerStorage")
	if frozen then
		local driven = H.check(course:FindFirstChild(name), `no moving part {name}`)
		local still = driven:Clone()
		driven.Parent = storage
		still.Parent = course
		return `{name} frozen at {tostring(still.Position)}`
	end
	local driven = H.check(storage:FindFirstChild(name), `{name} was not frozen`)
	local still = course:FindFirstChild(name)
	if still then
		still:Destroy()
	end
	driven.Parent = course
	return `{name} moving again`
end

-- Turns a pickup's touch off (no effect on whoever walks onto it) or back on.
function H.disableCoursePickup(name, disabled)
	local course = H.waitFor("Platformer course", 15, function()
		return workspace:FindFirstChild("Platformer")
	end)
	local pickup = H.check(course:FindFirstChild(name), `no pickup {name}`)
	pickup.CanTouch = not disabled
	return `{name} CanTouch {pickup.CanTouch}`
end
-- === end Platformer mechanics fixtures
-- end feature: platformer
