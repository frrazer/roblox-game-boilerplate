--!strict
-- Rhythm report (docs/features/platformer.md, Rhythm): how each stage plays over time, from level data alone.
-- Pure: no instances, no requires, so Lune, level:prove and a Studio scenario step load it.
--
-- For every Tester speed, the Tester's route (Route.Plan) is timed leg by leg: the ground path at that walk
-- speed, plus whatever a jump's airtime adds. Each leg ends on a beat:
--   hard   a tight jump, a gap of at least HardReach of the range, a landing of NarrowArea or less, or a
--          landing within HazardNear of a hazard or a moving part's path;
--   rest   a walk, a checkpoint or the finish, or a landing of RestArea or more;
--   normal anything else.
-- Novelty is a checkpoint, a hard beat, or the first sight of a hazard, moving part or pickup. Alerts:
-- NoveltySeconds with no novelty, and HardBeatsWithoutCheckpoint hard beats in one stage (checkpoint to
-- checkpoint). Every threshold comes from Config.Rhythm.

type Box = { Name: string, Position: { number }, Size: { number } }
-- Same shapes as Reach / Route (kept here so this module has no requires).
type Jump = { From: string, To: string, Gap: number, Rise: number, Range: number?, Verdict: string }
type Leg = {
	Kind: string,
	From: Box?,
	To: Box,
	RunUp: { number }?,
	Aim: { number },
	Checkpoint: number?,
	Finish: boolean,
	Label: string,
	Pickup: { Name: string }?,
}
type StagePlan = { Stage: number, Legs: { Leg }, Movers: { string } }
type Plan = { Speed: number, Stages: { StagePlan }, Hazards: { Box } }
type Report = { Jumps: { Jump } }
type Movement = { Gravity: number, JumpPower: number }
export type Settings = {
	NoveltySeconds: number,
	HardBeatsWithoutCheckpoint: number,
	HardReach: number,
	NarrowArea: number,
	HazardNear: number,
	RestArea: number,
}
-- One Tester speed to time the course at: Plan and Report from Reach.Check / Route.Plan at that speed.
export type Run = { Name: string, Speed: number, Plan: Plan, Report: Report }

export type BeatKind = "hard" | "rest" | "normal"
export type Beat = {
	At: number,
	Kind: BeatKind,
	Label: string,
	Why: string,
	Novelty: string?,
}
export type StageRun = { Name: string, Speed: number, Seconds: number, Beats: { Beat }, Alerts: { string } }
export type StageRhythm = { Stage: number, Runs: { StageRun } }
export type Result = { Stages: { StageRhythm }, Alerts: { string }, Lines: { string } }

local Rhythm = {}

local function top(box: Box): number
	return box.Position[2] + box.Size[2] / 2
end

local function area(box: Box): number
	return box.Size[1] * box.Size[3]
end

local function flat(a: { number }, b: { number }): number
	return math.sqrt((b[1] - a[1]) ^ 2 + (b[3] - a[3]) ^ 2)
end

-- Horizontal gap between two footprints (0 when they overlap), for boxes at the landing's height.
local function apart(a: Box, b: Box): number
	local dx = math.max(math.abs(a.Position[1] - b.Position[1]) - (a.Size[1] + b.Size[1]) / 2, 0)
	local dz = math.max(math.abs(a.Position[3] - b.Position[3]) - (a.Size[3] + b.Size[3]) / 2, 0)
	return math.sqrt(dx * dx + dz * dz)
end

-- Hazards (and moving parts' paths) near a landing: within `near` studs and at its height.
local function nearby(landing: Box, hazards: { Box }, near: number): { Box }
	local list = {}
	local height = top(landing)
	for _, hazard in hazards do
		local low, high = hazard.Position[2] - hazard.Size[2] / 2, hazard.Position[2] + hazard.Size[2] / 2
		if high >= height - 1 and low <= height + 6 and apart(landing, hazard) <= near then
			table.insert(list, hazard)
		end
	end
	return list
end

-- Time in the air of a jump landing `rise` studs higher (or at the apex time when it cannot be gained).
local function airtime(movement: Movement, rise: number): number
	local v0, g = movement.JumpPower, movement.Gravity
	local discriminant = v0 * v0 - 2 * g * rise
	return (v0 + math.sqrt(math.max(discriminant, 0))) / g
end

local function classify(
	leg: Leg,
	jump: Jump?,
	hazards: { Box },
	settings: Settings
): (BeatKind, string, { Box })
	local near = if leg.Kind == "Jump" or leg.Kind == "Walk"
		then nearby(leg.To, hazards, settings.HazardNear)
		else {}
	if leg.Kind == "Jump" and jump then
		if jump.Verdict == "Tight" or jump.Verdict == "Impossible" then
			return "hard", `{string.lower(jump.Verdict)} jump`, near
		elseif jump.Range and jump.Gap >= settings.HardReach * jump.Range then
			return "hard", string.format("long jump, %.0f%% of range", jump.Gap / jump.Range * 100), near
		elseif area(leg.To) <= settings.NarrowArea then
			return "hard", string.format("narrow landing, %.0f studs squared", area(leg.To)), near
		elseif #near > 0 then
			return "hard", `near {near[1].Name}`, near
		end
	end
	if leg.Finish then
		return "rest", "finish", near
	elseif leg.Checkpoint then
		return "rest", "checkpoint", near
	elseif leg.Kind == "Walk" then
		return "rest", "walk", near
	elseif leg.Kind ~= "Pickup" and area(leg.To) >= settings.RestArea then
		return "rest", "wide landing", near
	end
	return "normal", if leg.Kind == "Pickup" then "pickup" else "jump", near
end

-- One stage at one speed: its beats, its time and its alerts. `seen` carries first sightings across stages.
function Rhythm.Stage(
	entry: StagePlan,
	start: Box,
	run: Run,
	movement: Movement,
	settings: Settings,
	seen: { [string]: boolean }
): StageRun
	local jumps: { [string]: Jump } = {}
	for _, jump in run.Report.Jumps do
		jumps[`{jump.From} -> {jump.To}`] = jump
	end
	local movers: { [string]: boolean } = {}
	for _, stage in run.Plan.Stages do
		for _, name in stage.Movers do
			movers[name] = true
		end
	end
	local speed = run.Speed
	local at = 0
	local position = { start.Position[1], top(start), start.Position[3] }
	local beats: { Beat } =
		{ { At = 0, Kind = "rest", Label = start.Name, Why = "checkpoint", Novelty = "checkpoint" } }
	-- Moving parts in a stage are seen from its start.
	local sights = {}
	for _, name in entry.Movers do
		if not seen[name] then
			seen[name] = true
			table.insert(sights, `moving {name}`)
		end
	end
	if #sights > 0 then
		beats[1].Novelty = `checkpoint, {table.concat(sights, ", ")}`
	end
	for _, leg in entry.Legs do
		if leg.Kind ~= "Approach" then
			local jump = if leg.From then jumps[`{leg.From.Name} -> {leg.To.Name}`] else nil
			local ground = 0
			if leg.RunUp then
				ground = flat(position, leg.RunUp) + flat(leg.RunUp, leg.Aim)
			else
				ground = flat(position, leg.Aim)
			end
			local seconds = ground / speed
			if leg.Kind == "Jump" and jump then
				seconds += math.max(airtime(movement, jump.Rise) - jump.Gap / speed, 0)
			end
			at += seconds
			position = leg.Aim
			local kind: BeatKind, why, near = classify(leg, jump, run.Plan.Hazards, settings)
			local novelty = {}
			if kind == "hard" then
				table.insert(novelty, "hard")
			end
			if leg.Checkpoint or leg.Finish then
				table.insert(novelty, "checkpoint")
			end
			for _, hazard in near do
				if not seen[hazard.Name] then
					seen[hazard.Name] = true
					table.insert(
						novelty,
						if movers[hazard.Name] then `moving {hazard.Name}` else `hazard {hazard.Name}`
					)
				end
			end
			if leg.Pickup and not seen[leg.Pickup.Name] then
				seen[leg.Pickup.Name] = true
				table.insert(novelty, `pickup {leg.Pickup.Name}`)
			end
			local reached: Beat = {
				At = at,
				Kind = kind,
				Label = if leg.Pickup then leg.Pickup.Name else leg.To.Name,
				Why = why,
				Novelty = if #novelty > 0 then table.concat(novelty, ", ") else nil,
			}
			table.insert(beats, reached)
		end
	end
	local alerts = {}
	local last = beats[1]
	for _, beat in beats do
		if beat.Novelty then
			if beat.At - last.At > settings.NoveltySeconds then
				table.insert(
					alerts,
					string.format(
						"stage %d at speed %d: %.1f s without novelty, %s to %s (limit %d s)",
						entry.Stage,
						speed,
						beat.At - last.At,
						last.Label,
						beat.Label,
						settings.NoveltySeconds
					)
				)
			end
			last = beat
		end
	end
	local hard = {}
	for _, beat in beats do
		if beat.Kind == "hard" then
			table.insert(hard, beat.Label)
		end
	end
	if #hard >= settings.HardBeatsWithoutCheckpoint then
		table.insert(
			alerts,
			`stage {entry.Stage} at speed {speed}: {#hard} hard beats without a checkpoint ({table.concat(
				hard,
				", "
			)}; limit {settings.HardBeatsWithoutCheckpoint})`
		)
	end
	return { Name = run.Name, Speed = speed, Seconds = at, Beats = beats, Alerts = alerts }
end

-- The rhythm of every stage at every run's speed, with report lines and alerts.
function Rhythm.Report(
	level: { Stages: { { Platforms: { Box } } } },
	runs: { Run },
	movement: Movement,
	settings: Settings
): Result
	local result: Result = { Stages = {}, Alerts = {}, Lines = {} }
	local seen: { { [string]: boolean } } = {}
	for index in runs do
		seen[index] = {}
	end
	for stageIndex, stage in level.Stages do
		local start = stage.Platforms[1]
		local entry: StageRhythm = { Stage = stageIndex, Runs = {} }
		table.insert(result.Stages, entry)
		if start then
			for index, run in runs do
				local plan = run.Plan.Stages[stageIndex]
				if plan then
					table.insert(entry.Runs, Rhythm.Stage(plan, start, run, movement, settings, seen[index]))
				end
			end
		end
		local times = {}
		for _, stageRun in entry.Runs do
			table.insert(
				times,
				string.format(
					"%.1f s at %s speed %d",
					stageRun.Seconds,
					string.lower(stageRun.Name),
					stageRun.Speed
				)
			)
		end
		table.insert(result.Lines, `Rhythm stage {stageIndex}: {table.concat(times, ", ")}`)
		for _, stageRun in entry.Runs do
			local counts = { hard = 0, rest = 0, normal = 0 }
			local beats = {}
			for _, beat in stageRun.Beats do
				counts[beat.Kind] += 1
				table.insert(
					beats,
					string.format(
						"%s %.1f %s (%s%s)",
						beat.Kind,
						beat.At,
						beat.Label,
						beat.Why,
						if beat.Novelty then `; new: {beat.Novelty}` else ""
					)
				)
			end
			table.insert(
				result.Lines,
				`  speed {stageRun.Speed}: {counts.hard} hard, {counts.rest} rest, {counts.normal} normal: {table.concat(
					beats,
					" | "
				)}`
			)
			for _, alert in stageRun.Alerts do
				table.insert(result.Alerts, alert)
				table.insert(result.Lines, `  ALERT rhythm: {alert}`)
			end
		end
	end
	return result
end

return Rhythm
