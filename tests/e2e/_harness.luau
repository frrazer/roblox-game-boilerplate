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
-- without touch. The dynamic thumbstick counts as its drawn pad (the union of its shown images), not its input
-- frame (40% x 2/3 of the screen): phone HUD keys sit above the pad, inside that frame (docs/design-system.md).
-- Each entry has Name, AbsolutePosition and AbsoluteSize.
function H.touchControls()
	local controls = {}
	local touchGui = H.player().PlayerGui:FindFirstChild("TouchGui")
	if touchGui and touchGui.Enabled then
		for _, name in { "JumpButton", "DynamicThumbstickFrame", "ThumbstickFrame" } do
			local control = touchGui:FindFirstChild(name, true)
			if control and control:IsA("GuiObject") and H.shown(control) then
				if name ~= "DynamicThumbstickFrame" then
					table.insert(controls, control)
					continue
				end
				local low, high = nil, nil
				for _, image in control:GetDescendants() do
					if image:IsA("ImageLabel") and H.shown(image) and image.ImageTransparency < 1 then
						local at, size = image.AbsolutePosition, image.AbsoluteSize
						low = if low then low:Min(at) else at
						high = if high then high:Max(at + size) else at + size
					end
				end
				if low and high then
					table.insert(controls, { Name = name, AbsolutePosition = low, AbsoluteSize = high - low })
				end
			end
		end
	end
	return controls
end

-- Bring a scrollable key fully into its viewport before measuring or pressing it.
function H.reveal(button)
	local body = button:FindFirstAncestorWhichIsA("ScrollingFrame")
	if not body then
		return
	end
	for _ = 1, 5 do
		local top = button.AbsolutePosition.Y - body.AbsolutePosition.Y
		local bottom = top + button.AbsoluteSize.Y - body.AbsoluteWindowSize.Y
		local offset = if top < -0.5 then top else if bottom > 0.5 then bottom else 0
		if offset == 0 then
			return
		end
		body.CanvasPosition += Vector2.new(0, offset)
		task.wait()
	end
	error(`{button.Name} cannot scroll fully into view`)
end

-- Client: a tap where a player's finger or mouse would land: the centre of the GuiObject, in screen pixels.
function H.tap(button)
	H.reveal(button)
	local origin = Instance.new("ScreenGui")
	origin.ScreenInsets = Enum.ScreenInsets.None
	origin.Parent = H.player().PlayerGui
	task.wait()
	local center = button.AbsolutePosition + button.AbsoluteSize / 2 - origin.AbsolutePosition
	origin:Destroy()
	local input =
		H.check(game:GetService("UserInputService"):CreateVirtualInput(), "virtual input unavailable")
	input:SendMousePosition(center)
	input:SendMouseButton(center, Enum.UserInputType.MouseButton1, true, 0)
	task.wait(0.05)
	input:SendMouseButton(center, Enum.UserInputType.MouseButton1, false, 0)
end

function H.checkRewardToast(menu, prefix)
	local notifications = H.player().PlayerGui.Notifications
	local panel = menu:FindFirstChild("Panel", true)
	H.waitFor("visible reward notification", 3, function()
		for _, toast in notifications:GetDescendants() do
			if toast.Name == "Toast" and H.shown(toast) then
				local label = toast:FindFirstChild("Label", true)
				if label and string.find(label.Text, prefix, 1, true) then
					return true
				end
			end
		end
		return false
	end)
	for _, toast in notifications:GetDescendants() do
		if toast.Name == "Toast" and H.shown(toast) then
			-- Top and centred (Layout.Toasts), never over the menu's title band and close key.
			local band = panel:FindFirstChild("Band", true)
			H.check(
				band and toast.AbsolutePosition.Y >= band.AbsolutePosition.Y + band.AbsoluteSize.Y,
				"reward toast covers the menu's title band"
			)
			local screen = notifications.AbsolutePosition.X + notifications.AbsoluteSize.X / 2
			H.check(
				math.abs(toast.AbsolutePosition.X + toast.AbsoluteSize.X / 2 - screen) <= 2,
				"reward toast is not centred"
			)
			H.check(
				toast.AbsolutePosition.Y + toast.AbsoluteSize.Y
					<= notifications.AbsolutePosition.Y + notifications.AbsoluteSize.Y * 0.65 + 2,
				"reward toast is not at the top"
			)
			for _, control in H.touchControls() do
				local a, b = toast.AbsolutePosition, control.AbsolutePosition
				local s, t = toast.AbsoluteSize, control.AbsoluteSize
				H.check(
					a.X >= b.X + t.X or b.X >= a.X + s.X or a.Y >= b.Y + t.Y or b.Y >= a.Y + s.Y,
					"reward toast overlaps " .. control.Name
				)
			end
		end
	end
end

function H.closeDaily()
	local daily = H.player().PlayerGui:FindFirstChild("DailyReward")
	if daily and daily.Enabled then
		H.tap(H.check(daily:FindFirstChild("Close", true), "Daily has no Close key"))
		H.waitFor("daily reward window closed", 5, function()
			return not daily.Enabled
		end)
	end
end

-- Verify departure in the server that is closing. Studio can destroy both play datamodels before MCP replies.
function H.expectDeparture()
	H.check(
		not string.find(H.log(), "[Analytics] session end", 1, true),
		"session ended before the player left"
	)
	local tag = "QADEPART|" .. game:GetService("HttpService"):GenerateGUID(false) .. "|"
	game:BindToClose(function()
		local ok, value = pcall(function()
			local line = H.waitFor("analytics session end", 12, function()
				return string.match(H.log(), "%[Analytics%] session end %d+ %w+ [^\n]+")
			end)
			H.check(not string.find(line, " Loading ", 1, true), `departure screen still Loading: {line}`)
			return line
		end)
		print(tag .. game:GetService("HttpService"):JSONEncode({ ok = ok, value = tostring(value) }))
	end)
	return { departureTag = tag }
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
		H.waitFor("respawn at the stage start", tester.RespawnSeconds, function()
			local _, humanoid, root = body()
			return humanoid and humanoid.Health > 0 and root and onBox(root, pad)
		end)
		watchDeath()
	end

	-- A Probe (Route.Plan): walk onto the hazard with the stick until it kills; the death must be that hazard's
	-- and the character must come back alive on the stage's start pad. nil when all of that happened.
	local function touchHazard(entry, probe)
		local limit = os.clock() + tester.HazardTouchSeconds
		while not state.died do
			task.wait()
			local _, humanoid, root = body()
			if not (humanoid and root) then
				return { Kind = "Setup", Detail = "character missing" }
			end
			if os.clock() > limit then
				return {
					Kind = "HarmlessHazard",
					Detail = `walked onto {probe.Hazard}: no death within {tester.HazardTouchSeconds} s`,
				}
			end
			steer(root, probe.Aim, 0.5, 0.5)
			input.jump = false
		end
		input.direction, input.jump = Vector3.zero, false
		local cause = state.died
		if cause ~= `hazard {probe.Hazard}` then
			return { Kind = "UndesignedDeath", Detail = `{cause} while walking onto {probe.Hazard}` }
		end
		local pad = P.Level.Stages[entry.Stage].Platforms[1]
		local limitRespawn = os.clock() + tester.RespawnSeconds
		while true do
			local _, humanoid, root = body()
			if humanoid and humanoid.Health > 0 and root and onBox(root, pad) then
				break
			elseif os.clock() > limitRespawn then
				return {
					Kind = "NoRespawn",
					Detail = `after {probe.Hazard}: not back on {pad.Name} within {tester.RespawnSeconds} s`,
				}
			end
			task.wait(0.1)
		end
		watchDeath()
		return nil
	end

	local function playStageLegs(entry)
		local deaths, probed = {}, {}
		local deadline = os.clock() + tester.StageSeconds
		local first = 1
		-- Hazards to touch once on purpose, by the platform they lie on.
		local probes = {}
		for _, probe in entry.Probes do
			probes[probe.On] = probe
		end
		if entry.Stage > 1 and player:GetAttribute("PlatformerStage") ~= entry.Stage then
			return { Kind = "MissedCheckpoint", Detail = `stage {entry.Stage} is not the current stage` }
		end
		local function replayFromStart()
			first = 1
			while entry.Legs[first] and entry.Legs[first].Kind == "Approach" do
				first += 1
			end
		end
		while true do
			local failure, death, at
			local touched = false
			for index = first, #entry.Legs do
				at = entry.Legs[index]
				failure, death = playLeg(at, deadline)
				if failure or death then
					break
				end
				local probe = probes[at.To.Name]
				if probe then
					probes[at.To.Name] = nil
					failure = touchHazard(entry, probe)
					if not failure then
						table.insert(probed, probe.Hazard)
						touched = true
					end
					break
				end
			end
			input.direction, input.jump = Vector3.zero, false
			if failure then
				failure.Deaths, failure.Probed = deaths, probed
				return failure
			elseif touched then
				-- Back on the start pad after the deliberate touch: replay the stage, with a fresh time budget.
				deadline = os.clock() + tester.StageSeconds
				replayFromStart()
			elseif death then
				table.insert(deaths, `{death} on {at.Label}`)
				if not Route.Designed(death) then
					return { Kind = "UndesignedDeath", Detail = `{death} on {at.Label}`, Deaths = deaths }
				elseif #deaths > tester.HazardRetries then
					return { Kind = "HazardDeaths", Detail = table.concat(deaths, "; "), Deaths = deaths }
				end
				awaitRespawn(entry)
				-- The respawn is at the stage's start pad: replay from there (the approach is behind it).
				replayFromStart()
			else
				return { Deaths = deaths, Probed = probed }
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
						Probed = outcome.Probed,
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
	H.closeDaily()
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

-- === Plan-angle cameras (ticket 21, tests/e2e/level-final.luau). Client only: holds the camera on the built
-- course from one Plan view, with the angles from Config.Plans (shared with tools/platformer/Plans.luau).
-- overview: yaw/pitch three-quarter from the -X -Z side; top: straight down, the longer axis left to right;
-- side: level, perpendicular to the longer axis. Each view fits the course's bounding box.
function H.planCamera(view)
	local P = H.platformer()
	local course = H.waitFor("Platformer course", 15, function()
		return workspace:FindFirstChild("Platformer")
	end)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, part in course:GetDescendants() do
		if part:IsA("BasePart") then
			local half = part.Size / 2
			low, high = low:Min(part.Position - half), high:Max(part.Position + half)
		end
	end
	H.check(low.X < high.X, "the course has no parts")
	local center, size = (low + high) / 2, high - low
	local camera = workspace.CurrentCamera
	local tanV = math.tan(math.rad(camera.FieldOfView) / 2)
	local aspect = camera.ViewportSize.X / math.max(camera.ViewportSize.Y, 1)
	local margin = 1.1
	local alongZ = size.Z >= size.X
	local along, across = if alongZ then size.Z else size.X, if alongZ then size.X else size.Z
	local cframe
	if view == "overview" then
		local yaw, pitch = math.rad(P.Config.Plans.Yaw), math.rad(P.Config.Plans.Pitch)
		local look =
			Vector3.new(math.cos(yaw) * math.cos(pitch), -math.sin(pitch), math.sin(yaw) * math.cos(pitch))
		local distance = size.Magnitude / 2 * margin / math.min(tanV, tanV * aspect)
		cframe = CFrame.lookAt(center - look * distance, center)
	elseif view == "top" then
		-- Looking down, screen right is the longer axis (+Z, else +X).
		local up = if alongZ then Vector3.xAxis else -Vector3.zAxis
		local height = math.max(along / (2 * tanV * aspect), across / (2 * tanV)) * margin + size.Y / 2
		cframe = CFrame.lookAt(center + Vector3.yAxis * height, center, up)
	elseif view == "side" then
		-- Level, screen right along the longer axis: from -X looking +X, else from +Z looking -Z.
		local look = if alongZ then Vector3.xAxis else -Vector3.zAxis
		local distance = math.max(along / (2 * tanV * aspect), size.Y / (2 * tanV)) * margin + across / 2
		cframe = CFrame.lookAt(center - look * distance, center)
	else
		error(`unknown Plan view {view}: overview, top or side`, 2)
	end
	H.holdCamera(cframe)
	task.wait(0.5)
	return {
		view = view,
		yaw = P.Config.Plans.Yaw,
		pitch = P.Config.Plans.Pitch,
		camera = tostring(cframe.Position),
		lookAt = tostring(center),
	}
end
-- === end Plan-angle cameras
-- end feature: platformer
