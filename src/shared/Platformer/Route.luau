--!strict
-- The Tester's route and verdict (docs/features/platformer.md, Tester). Pure: no instances, no requires, so
-- Lune loads it and a Studio scenario step can require a fresh copy.
--
-- Plan: from the level data and a jump report judged at the Tester's speed (Reach.Check with
-- Route.AtSpeed), the legs a player's controls follow: walk to the first start pad, then for every step a
-- run-up point on the takeoff platform and an aim point on the landing one, kept clear of hazards. Steps the
-- character cannot make at that speed are stage problems; what the Tester cannot play is an owner test.
-- Moving parts are kept clear of as the box their path sweeps; a pickup is a leg of its own, walked onto
-- so its effect on the character can be observed. A static hazard lying on a platform is touched once on
-- purpose (a Probe): the live run walks onto it after landing on that platform, must die from it and respawn
-- at the stage start, then replays the stage. MoverCheck and PickupCheck judge what a live run saw.
-- Judge: the per-stage outcomes of a live run (or of the plan alone) into pass/fail lines with a reason.

type Box = { Name: string, Position: { number }, Size: { number } }
type Stage = { Platforms: { Box }, Hazards: { Box }?, Movers: { any }?, Pickups: { any }? }
export type Level = { Name: string, Stages: { Stage } }
-- Same shape as Reach.Jump / Reach.Report (kept here so this module has no requires).
type Jump = {
	Stage: number,
	From: string,
	To: string,
	Gap: number,
	Rise: number,
	Range: number?,
	Verdict: string,
	Takeoff: { number },
	Landing: { number },
}
-- Same shape as Reach.Part.
type Part = {
	Stage: number,
	Kind: "Mover" | "Pickup",
	Name: string,
	Box: Box,
	Pickup: { Name: string, On: string, JumpPower: number, Seconds: number }?,
	Problem: string?,
}
type Report = { Jumps: { Jump }, Parts: { Part }? }
type Movement = {
	Gravity: number,
	JumpPower: number,
	WalkSpeed: number,
	AutoStep: number,
	MinStand: number,
}
export type Tester = {
	RunUp: number,
	HazardClearance: number,
	[string]: any,
}

-- Approach: walk to the first start pad from wherever the character spawned. Walk: no gap. Pickup: walk onto
-- a pickup on the platform the character stands on. Jump: the rest.
export type Kind = "Approach" | "Walk" | "Pickup" | "Jump"
export type Leg = {
	Stage: number,
	Kind: Kind,
	From: Box?,
	To: Box,
	-- Where the straight run toward the takeoff edge starts ({ x, y, z }, on From's top).
	RunUp: { number }?,
	-- Where the character steers to on To's top.
	Aim: { number },
	-- Stage whose checkpoint To is, or nil. Finish: To is the course's finish.
	Checkpoint: number?,
	Finish: boolean,
	Label: string,
	-- Pickup legs: the effect the character must show once on it.
	Pickup: { Name: string, JumpPower: number, Seconds: number }?,
}
-- A deliberate hazard touch: after landing on platform On, walk onto Aim (the hazard's top centre) once.
export type Probe = { Hazard: string, On: string, Aim: { number } }
-- Movers: names of the stage's moving parts, which the live run samples to see them move.
export type StagePlan = {
	Stage: number,
	Legs: { Leg },
	Problems: { string },
	OwnerTests: { string },
	Movers: { string },
	Probes: { Probe },
}
-- Hazards: every box the route keeps clear of, static hazards and moving parts' swept paths.
export type Plan = { Level: string, Speed: number, Ok: boolean, Stages: { StagePlan }, Hazards: { Box } }

-- What one stage did in a live run. Failure kinds: MissedCheckpoint, Stuck, UndesignedDeath, Timeout,
-- OffRoute, MissedJump, HazardDeaths, FrozenMover, NoEffect, HarmlessHazard, NoRespawn, Setup. Seconds: how
-- long the stage took. Probed: the hazards touched on purpose that killed and respawned at the stage start.
export type Outcome = {
	Stage: number,
	Ok: boolean,
	Kind: string?,
	Detail: string?,
	Deaths: { string }?,
	Seconds: number?,
	Probed: { string }?,
}
export type StageVerdict = { Stage: number, Status: "pass" | "fail" | "not reached", Reason: string }
export type Verdict = {
	Level: string,
	Speed: number,
	Ok: boolean,
	Stages: { StageVerdict },
	OwnerTests: { string },
	Lines: { string },
}

local BOX_FIELDS = { Name = true, Position = true, Size = true }

local Route = {}

-- The movement profile at another walk speed (the jump check's horizontal speed).
function Route.AtSpeed(movement: Movement, speed: number): Movement
	local copy = table.clone(movement)
	copy.WalkSpeed = speed
	return copy
end

-- A copy of the level with one platform moved by `offset` ({ dx, dy, dz }): the out-of-reach fixture.
function Route.Moved(level: Level, name: string, offset: { number }): Level
	local found = false
	local stages = {}
	for _, stage in level.Stages do
		local platforms = {}
		for _, box in stage.Platforms do
			local position = table.clone(box.Position)
			if box.Name == name then
				found = true
				for axis = 1, 3 do
					position[axis] += offset[axis]
				end
			end
			table.insert(platforms, { Name = box.Name, Position = position, Size = table.clone(box.Size) })
		end
		table.insert(
			stages,
			{ Platforms = platforms, Hazards = stage.Hazards, Movers = stage.Movers, Pickups = stage.Pickups }
		)
	end
	if not found then
		error(`no platform named {name} in level {level.Name}`, 2)
	end
	return { Name = level.Name, Stages = stages }
end

-- A copy of the level with one mover's or pickup's fields replaced: the frozen-mover ({ Speed = 0 }) and
-- no-effect-pickup ({ JumpPower = base }) fixtures.
function Route.Changed(level: Level, name: string, fields: { [string]: any }): Level
	local found = false
	local stages = {}
	for _, stage in level.Stages do
		local lists = {}
		for _, key in { "Movers", "Pickups" } do
			local source = (stage :: any)[key]
			if source then
				local list = {}
				for _, item in source do
					local copy = table.clone(item)
					if item.Name == name then
						found = true
						for field, value in fields do
							copy[field] = value
						end
					end
					table.insert(list, copy)
				end
				lists[key] = list
			end
		end
		table.insert(stages, {
			Platforms = stage.Platforms,
			Hazards = stage.Hazards,
			Movers = lists.Movers,
			Pickups = lists.Pickups,
		})
	end
	if not found then
		error(`no mover or pickup named {name} in level {level.Name}`, 2)
	end
	return { Name = level.Name, Stages = stages }
end

local function top(box: Box): number
	return box.Position[2] + box.Size[2] / 2
end

-- Horizontal distance from (x, z) to a box's footprint shrunk by `inset` (0 inside it).
function Route.Outside(box: Box, x: number, z: number, inset: number): number
	local hx = math.max(box.Size[1] / 2 - inset, 0)
	local hz = math.max(box.Size[3] / 2 - inset, 0)
	local dx = math.max(math.abs(x - box.Position[1]) - hx, 0)
	local dz = math.max(math.abs(z - box.Position[3]) - hz, 0)
	return math.sqrt(dx * dx + dz * dz)
end

-- Nearest horizontal distance from (x, z) to any hazard whose height reaches the landing top.
local function clearance(hazards: { Box }, x: number, z: number, height: number): number
	local nearest = math.huge
	for _, hazard in hazards do
		local low, high = hazard.Position[2] - hazard.Size[2] / 2, hazard.Position[2] + hazard.Size[2] / 2
		if high >= height - 1 and low <= height + 6 then
			nearest = math.min(nearest, Route.Outside(hazard, x, z, 0))
		end
	end
	return nearest
end

-- Aim point on a platform's top: its centre, or when a hazard is closer than `wanted`, the point of the
-- inset top farthest from every hazard (ties: nearest the centre).
local function aim(box: Box, hazards: { Box }, wanted: number): { number }
	local cx, cz, height = box.Position[1], box.Position[3], top(box)
	if clearance(hazards, cx, cz, height) >= wanted then
		return { cx, height, cz }
	end
	local hx = math.max(box.Size[1] / 2 - 1.5, 0)
	local hz = math.max(box.Size[3] / 2 - 1.5, 0)
	local best, bestClear, bestOff = { cx, height, cz }, -1, math.huge
	for i = 0, 8 do
		for j = 0, 8 do
			local x, z = cx - hx + 2 * hx * i / 8, cz - hz + 2 * hz * j / 8
			local clear = math.min(clearance(hazards, x, z, height), wanted)
			local off = (x - cx) ^ 2 + (z - cz) ^ 2
			if clear > bestClear + 1e-9 or (math.abs(clear - bestClear) <= 1e-9 and off < bestOff) then
				best, bestClear, bestOff = { x, height, z }, clear, off
			end
		end
	end
	return best
end

-- Run-up point: `distance` back from the takeoff edge, away from the landing, kept 1 stud inside From.
local function runUp(from: Box, jump: Jump, target: { number }, distance: number): { number }
	local dx, dz = jump.Landing[1] - jump.Takeoff[1], jump.Landing[3] - jump.Takeoff[3]
	local length = math.sqrt(dx * dx + dz * dz)
	if length < 1e-6 then
		dx, dz = target[1] - from.Position[1], target[3] - from.Position[3]
		length = math.max(math.sqrt(dx * dx + dz * dz), 1e-6)
	end
	local x, z = jump.Takeoff[1] - dx / length * distance, jump.Takeoff[3] - dz / length * distance
	local hx = math.max(from.Size[1] / 2 - 1, 0)
	local hz = math.max(from.Size[3] / 2 - 1, 0)
	x = math.clamp(x, from.Position[1] - hx, from.Position[1] + hx)
	z = math.clamp(z, from.Position[3] - hz, from.Position[3] + hz)
	return { x, top(from), z }
end

-- The Tester's legs through `level`, from `report` = Reach.Check(level, Route.AtSpeed(movement, speed), ...).
-- A leg into a stage's start pad belongs to the stage before it: that stage passes when its checkpoint fires.
function Route.Plan(level: Level, report: Report, tester: Tester, speed: number): Plan
	local hazards: { Box } = {}
	local plan: Plan = { Level = level.Name, Speed = speed, Ok = true, Stages = {}, Hazards = hazards }
	local boxes: { [string]: Box } = {}
	local starts: { [string]: number } = {}
	for index, stage in level.Stages do
		local entry: StagePlan =
			{ Stage = index, Legs = {}, Problems = {}, OwnerTests = {}, Movers = {}, Probes = {} }
		plan.Stages[index] = entry
		for position, box in stage.Platforms do
			boxes[box.Name] = box
			if position == 1 then
				starts[box.Name] = index
			end
			for field in box :: any do
				if not BOX_FIELDS[field] then
					table.insert(
						entry.OwnerTests,
						`{box.Name} has "{field}", which the Tester does not model (moving or timed part)`
					)
				end
			end
		end
		local stageHazards: { Box } = stage.Hazards or {}
		for _, hazard in stageHazards do
			table.insert(hazards, hazard)
			-- The platform the hazard lies on (its footprint centre over the top, its bottom at the top).
			local bottom = hazard.Position[2] - hazard.Size[2] / 2
			local under: Box? = nil
			for _, box in stage.Platforms do
				if
					Route.Outside(box, hazard.Position[1], hazard.Position[3], 0) == 0
					and math.abs(top(box) - bottom) <= 1
				then
					under = box
					break
				end
			end
			if under then
				table.insert(entry.Probes, {
					Hazard = hazard.Name,
					On = under.Name,
					Aim = { hazard.Position[1], hazard.Position[2] + hazard.Size[2] / 2, hazard.Position[3] },
				})
			else
				table.insert(
					entry.OwnerTests,
					`{hazard.Name} kills and respawns at the stage start: it lies on no platform, so the Tester cannot walk onto it`
				)
			end
		end
		if #stage.Platforms == 0 then
			table.insert(entry.Problems, `stage {index} has no platforms`)
		end
	end
	local parts: { Part } = report.Parts or {}
	for _, part in parts do
		local entry = plan.Stages[part.Stage]
		if part.Problem then
			table.insert(entry.Problems, part.Problem)
		end
		if part.Kind == "Mover" then
			table.insert(hazards, part.Box)
			table.insert(entry.Movers, part.Name)
			table.insert(
				entry.OwnerTests,
				`{part.Name} kills on touch: the Tester steers clear of its whole path, so being hit stays an owner test`
			)
		end
	end
	local last = level.Stages[#level.Stages]
	local finish = last and last.Platforms[#last.Platforms]
	local first = level.Stages[1] and level.Stages[1].Platforms[1]
	if first then
		table.insert(plan.Stages[1].Legs, {
			Stage = 1,
			Kind = "Approach",
			From = nil,
			To = first,
			RunUp = nil,
			Aim = aim(first, hazards, tester.HazardClearance),
			Checkpoint = 1,
			Finish = first == finish,
			Label = `spawn -> {first.Name}`,
		})
	end
	for _, jump in report.Jumps do
		local from, to = boxes[jump.From], boxes[jump.To]
		local checkpoint = starts[jump.To]
		local owner = if checkpoint then checkpoint - 1 else jump.Stage
		local entry = plan.Stages[owner]
		local label = `{jump.From} -> {jump.To}`
		local target = aim(to, hazards, tester.HazardClearance)
		local walk = jump.Verdict == "Walk"
		table.insert(entry.Legs, {
			Stage = owner,
			Kind = if walk then "Walk" else "Jump",
			From = from,
			To = to,
			RunUp = if walk then nil else runUp(from, jump, target, tester.RunUp),
			Aim = target,
			Checkpoint = checkpoint,
			Finish = to == finish,
			Label = label,
		})
		local range = if jump.Range then string.format("%.1f", jump.Range) else "none (above the apex)"
		if jump.Verdict == "Impossible" then
			table.insert(
				entry.Problems,
				string.format(
					"%s unreachable at speed %d: gap %.1f, rise %.1f, range %s",
					label,
					speed,
					jump.Gap,
					jump.Rise,
					range
				)
			)
		elseif jump.Verdict == "Tight" then
			table.insert(
				entry.OwnerTests,
				`{label} is tight at speed {speed} (range {range}): needs a precise takeoff the Tester does not prove`
			)
		end
	end
	-- A pickup is walked onto right after landing on its platform; on a start pad, first thing in its stage.
	for _, part in parts do
		local pickup = part.Pickup
		local on = pickup and boxes[pickup.On]
		if pickup and on and not part.Problem then
			local entry = plan.Stages[part.Stage]
			local after = 0
			if starts[on.Name] == part.Stage then
				after = if entry.Legs[1] and entry.Legs[1].Kind == "Approach" then 1 else 0
			else
				for index, leg in entry.Legs do
					if leg.To == on then
						after = index
					end
				end
			end
			local leg: Leg = {
				Stage = part.Stage,
				Kind = "Pickup",
				From = on,
				To = on,
				RunUp = nil,
				Aim = { part.Box.Position[1], top(on), part.Box.Position[3] },
				Checkpoint = nil,
				Finish = false,
				Label = `pickup {pickup.Name} on {on.Name}`,
				Pickup = { Name = pickup.Name, JumpPower = pickup.JumpPower, Seconds = pickup.Seconds },
			}
			table.insert(entry.Legs, after + 1, leg)
		end
	end
	for _, entry in plan.Stages do
		if #entry.Problems > 0 then
			plan.Ok = false
		end
	end
	return plan
end

-- Farthest any sample got from the first one, in studs.
function Route.Travel(samples: { { number } }): number
	local first = samples[1]
	local farthest = 0
	for _, point in samples do
		local d = math.sqrt((point[1] - first[1]) ^ 2 + (point[2] - first[2]) ^ 2 + (point[3] - first[3]) ^ 2)
		farthest = math.max(farthest, d)
	end
	return farthest
end

-- A live moving part: nil when its sampled positions travelled at least `minTravel` studs, else the failure.
function Route.MoverCheck(name: string, samples: { { number } }, minTravel: number): string?
	if #samples < 2 then
		return `{name}: seen {#samples} times, not enough to tell it moves`
	end
	local travel = Route.Travel(samples)
	if travel < minTravel then
		return string.format(
			"%s is frozen: moved %.2f studs over %d samples (needs %.2f)",
			name,
			travel,
			#samples,
			minTravel
		)
	end
	return nil
end

-- A live pickup: nil when the character's JumpPower went from `before` to the pickup's, else the failure.
function Route.PickupCheck(
	pickup: { Name: string, JumpPower: number },
	before: number,
	after: number
): string?
	if math.abs(after - pickup.JumpPower) <= 0.01 and after > before then
		return nil
	end
	return string.format(
		"%s had no effect: JumpPower %.1f before, %.1f after (wanted %.1f)",
		pickup.Name,
		before,
		after,
		pickup.JumpPower
	)
end

-- A death is designed when a hazard caused it; a fall or anything else is not.
function Route.DeathCause(root: { number }, hazards: { Box }, touchedHazard: string?, killY: number): string
	if touchedHazard then
		return `hazard {touchedHazard}`
	end
	for _, hazard in hazards do
		if
			Route.Outside(hazard, root[1], root[3], 0) <= 1.5
			and math.abs(root[2] - hazard.Position[2]) <= hazard.Size[2] / 2 + 4
		then
			return `hazard {hazard.Name}`
		end
	end
	if root[2] <= killY + 5 then
		return `fell below KillY ({killY})`
	end
	return "killed with no hazard nearby"
end

function Route.Designed(cause: string): boolean
	return string.sub(cause, 1, 7) == "hazard "
end

-- Verdict per stage: plan problems refuse a stage before any live run; a live outcome refuses it with its
-- failure; a stage after a refused one is not reached. `outcomes` may be empty (headless judgement).
function Route.Judge(plan: Plan, outcomes: { Outcome }, live: boolean): Verdict
	local verdict: Verdict =
		{ Level = plan.Level, Speed = plan.Speed, Ok = true, Stages = {}, OwnerTests = {}, Lines = {} }
	local byStage: { [number]: Outcome } = {}
	for _, outcome in outcomes do
		byStage[outcome.Stage] = outcome
	end
	local blocked: number? = nil
	for _, entry in plan.Stages do
		local status: "pass" | "fail" | "not reached", reason
		local outcome = byStage[entry.Stage]
		if blocked then
			status, reason = "not reached", `stage {blocked} was refused`
		elseif #entry.Problems > 0 then
			status, reason = "fail", table.concat(entry.Problems, "; ")
		elseif outcome and not outcome.Ok then
			status, reason = "fail", `{outcome.Kind or "Failed"}: {outcome.Detail or "no detail"}`
		elseif outcome then
			local deaths = outcome.Deaths or {}
			local probed = outcome.Probed or {}
			local missed = {}
			for _, probe in entry.Probes do
				if not table.find(probed, probe.Hazard) then
					table.insert(missed, probe.Hazard)
				end
			end
			if #missed > 0 then
				status, reason = "fail", `Probe: {table.concat(missed, ", ")} never touched on purpose`
			else
				status = "pass"
				reason = `{#entry.Legs} legs`
				if outcome.Seconds then
					reason ..= string.format(" in %.1f s", outcome.Seconds)
				end
				if #probed > 0 then
					reason ..= `, {table.concat(probed, ", ")} touched: killed, respawned at the stage start`
				end
				if #deaths > 0 then
					reason ..= `, replayed after {table.concat(deaths, ", ")}`
				end
			end
		elseif live then
			status, reason = "fail", "Setup: no outcome recorded"
		else
			status, reason = "pass", `{#entry.Legs} legs planned`
			if #entry.Probes > 0 then
				reason ..= `, {#entry.Probes} hazard touch`
			end
		end
		if status ~= "pass" then
			verdict.Ok = false
			blocked = blocked or entry.Stage
		end
		table.insert(verdict.Stages, { Stage = entry.Stage, Status = status, Reason = reason })
		table.insert(
			verdict.Lines,
			`Stage {entry.Stage} {string.upper(status)} at speed {plan.Speed}: {reason}`
		)
		for _, test in entry.OwnerTests do
			table.insert(verdict.OwnerTests, `stage {entry.Stage}: {test}`)
			table.insert(verdict.Lines, `owner test needed: stage {entry.Stage}: {test}`)
		end
	end
	if #plan.Stages == 0 then
		verdict.Ok = false
		table.insert(verdict.Lines, "no stages to play")
	end
	return verdict
end

return Route
