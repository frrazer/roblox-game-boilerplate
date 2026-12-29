--!strict
-- The platformer's moving parts, pickups and rhythm report, headless: the sample's ball and pickup in the level
-- check, the frozen-ball and no-effect-pickup fixtures failing the check and the Tester's verdict, the live
-- checks on sampled positions and JumpPower, and the rhythm report with its alerts read from Config.Rhythm.
local process = require("@lune/process")
local Config = require("../../../src/shared/Features/Platformer/Config")
local Reach = require("../../../src/shared/Features/Platformer/Reach")
local Route = require("../../../src/shared/Features/Platformer/Route")
local Rhythm = require("../../../src/shared/Features/Platformer/Rhythm")
local Motion = require("../../../src/shared/Features/Platformer/Motion")
local Sample = require("../../../src/shared/Features/Platformer/Levels/Sample")

local tester = Config.Tester
local speeds = tester.Speeds
local base = Config.Movement

local function plan(level: any, speed: number): (Route.Plan, Reach.Report)
	local report = Reach.Check(level, Route.AtSpeed(base, speed), Config.Comfort)
	return Route.Plan(level, report, tester, speed), report
end

local function rhythm(level: any, settings: Rhythm.Settings?): Rhythm.Result
	local runs = {}
	for _, name in { "Slow", "Fast" } do
		local speed = (speeds :: any)[name]
		local route, report = plan(level, speed)
		table.insert(runs, { Name = name, Speed = speed, Plan = route :: any, Report = report :: any })
	end
	return Rhythm.Report(level, runs, base, settings or Config.Rhythm)
end

local function has(list: { string }, text: string): boolean
	return string.find(table.concat(list, "\n"), text, 1, true) ~= nil
end

-- The sample's ball and pickup: modelled by the level check, no problem.
local report = Reach.Check(Sample, base, Config.Comfort)
assert(report.Ok, table.concat(report.Problems, "; "))
assert(#report.Parts == 2, "one moving ball and one pickup")
local ball, boost = report.Parts[1], report.Parts[2]
assert(ball.Kind == "Mover" and ball.Name == tester.FrozenMover and ball.Stage == 1)
local swept = ball.Box
assert(swept.Position[1] == -6 and swept.Position[3] == 90, "the swept box is centred on the path")
assert(swept.Size[1] == 4 and swept.Size[3] == 24, "the swept box covers the path grown by the ball")
assert(boost.Kind == "Pickup" and boost.Name == tester.NoEffectPickup and boost.Stage == 3)
local pad = Sample.Stages[3].Platforms[1]
assert(boost.Box.Position[1] == pad.Position[1] and boost.Box.Position[3] == pad.Position[3])
assert(boost.Box.Position[2] == pad.Position[2] + pad.Size[2] / 2 + boost.Box.Size[2] / 2, "sits on its pad")

-- The Tester's route: keeps clear of the ball's path, walks onto the pickup first thing in stage 3.
for _, speed in { speeds.Slow, speeds.Fast } do
	local route = plan(Sample, speed)
	assert(route.Ok, `sample at speed {speed}`)
	assert(#route.Hazards == 2 and route.Hazards[2].Name == "Ball", "the swept path is a hazard zone")
	assert(route.Stages[1].Movers[1] == "Ball" and #route.Stages[2].Movers == 0)
	local first = route.Stages[3].Legs[1]
	assert(first.Kind == "Pickup" and first.To == pad and first.Pickup and first.Pickup.JumpPower == 56)
	for _, entry in route.Stages do
		for _, leg in entry.Legs do
			for _, point in { leg.Aim, leg.RunUp } do
				local p = point :: { number }?
				if p then
					assert(
						Route.Outside(swept, p[1], p[3], 0) >= tester.HazardClearance - 1e-9,
						`{leg.Label}: within {tester.HazardClearance} studs of the ball's path`
					)
				end
			end
		end
	end
	assert(has(Route.Judge(route, {}, false).OwnerTests, "Ball kills on touch"), "being hit is an owner test")
end

-- A pickup on a mid-stage platform is walked onto right after landing there.
local mid = Route.Changed(Sample, "JumpBoost", { On = "Pillar3" })
local midRoute = plan(mid, speeds.Slow)
for index, leg in midRoute.Stages[3].Legs do
	if leg.Kind == "Pickup" then
		assert(midRoute.Stages[3].Legs[index - 1].To.Name == "Pillar3" and leg.Aim[1] == 10)
	end
end
assert(not pcall(Route.Changed, Sample, "Nowhere", {}), "changing an unknown part is an error")

-- Frozen-ball fixture: the level check and the Tester refuse stage 1, the later stages are not reached.
local frozen = Route.Changed(Sample, tester.FrozenMover, { Speed = 0 })
assert(Sample.Stages[1].Movers and Sample.Stages[1].Movers[1].Speed == 8, "Changed copies the level")
local frozenReport = Reach.Check(frozen, base, Config.Comfort)
assert(
	not frozenReport.Ok and has(frozenReport.Problems, "Ball does not move"),
	table.concat(frozenReport.Problems)
)
for _, speed in { speeds.Slow, speeds.Fast } do
	local verdict = Route.Judge(plan(frozen, speed), {}, false)
	assert(not verdict.Ok and verdict.Stages[1].Status == "fail")
	assert(string.find(verdict.Stages[1].Reason, "Ball does not move", 1, true), verdict.Stages[1].Reason)
	assert(verdict.Stages[2].Status == "not reached")
end
local still = Route.Changed(Sample, "Ball", { Path = { { 0, 0, 0 } } })
assert(has(Reach.Check(still, base, Config.Comfort).Problems, "Ball has no path"))

-- No-effect-pickup fixture: a pickup at the base JumpPower (or lasting no time) is refused at stage 3.
local flat = Route.Changed(Sample, tester.NoEffectPickup, { JumpPower = base.JumpPower })
local flatReport = Reach.Check(flat, base, Config.Comfort)
assert(
	not flatReport.Ok and has(flatReport.Problems, "JumpBoost has no effect"),
	table.concat(flatReport.Problems)
)
local flatVerdict = Route.Judge(plan(flat, speeds.Slow), {}, false)
assert(flatVerdict.Stages[1].Status == "pass" and flatVerdict.Stages[3].Status == "fail")
assert(string.find(flatVerdict.Stages[3].Reason, "JumpBoost has no effect", 1, true))
assert(
	has(Reach.Check(Route.Changed(Sample, "JumpBoost", { Seconds = 0 }), base, 0.85).Problems, "lasts 0 s")
)
assert(
	has(
		Reach.Check(Route.Changed(Sample, "JumpBoost", { On = "Step1" }), base, 0.85).Problems,
		"not a platform"
	)
)

-- Live checks on what a run saw: the ball's sampled positions, the humanoid's JumpPower.
local mover = (Sample.Stages[1].Movers :: any)[1]
local function samples(speed: number): { { number } }
	local list = {}
	for step = 0, math.floor(tester.MoverSeconds / tester.MoverSample) do
		table.insert(list, Motion.At(mover.Path, speed, step * tester.MoverSample))
	end
	return list
end
assert(Route.MoverCheck("Ball", samples(mover.Speed), tester.MoverTravel) == nil, "the real ball moves")
local frozenProblem = Route.MoverCheck("Ball", samples(0), tester.MoverTravel)
assert(frozenProblem and string.find(frozenProblem, "Ball is frozen", 1, true), frozenProblem)
assert(Route.MoverCheck("Ball", { { 0, 0, 0 } }, 1), "one sample cannot prove motion")
local pickup = { Name = "JumpBoost", JumpPower = 56 }
assert(Route.PickupCheck(pickup, base.JumpPower, 56) == nil, "the boost raised JumpPower")
local noEffect = Route.PickupCheck(pickup, base.JumpPower, base.JumpPower)
assert(noEffect and string.find(noEffect, "JumpBoost had no effect", 1, true), noEffect)
-- Live verdicts: a frozen ball or a pickup with no effect refuses its stage, with the measured time kept.
local route = plan(Sample, speeds.Slow)
local live = Route.Judge(route, {
	{ Stage = 1, Ok = false, Kind = "FrozenMover", Detail = frozenProblem, Seconds = 6 },
}, true)
assert(not live.Ok and string.find(live.Stages[1].Reason, "FrozenMover: Ball is frozen", 1, true))
local noEffectRun = Route.Judge(route, {
	{ Stage = 1, Ok = true, Seconds = 6.25 },
	{ Stage = 2, Ok = true, Seconds = 7, Probed = { "HazardStrip" } },
	{ Stage = 3, Ok = false, Kind = "NoEffect", Detail = noEffect },
}, true)
assert(string.find(noEffectRun.Lines[1], "legs in 6.2 s", 1, true), noEffectRun.Lines[1])
assert(
	noEffectRun.Stages[3].Status == "fail" and string.find(noEffectRun.Stages[3].Reason, "NoEffect", 1, true)
)

-- Motion: ping-pong along the path, at rest when frozen; hits within the radius plus reach.
local path = { { 0, 0, 0 }, { 10, 0, 0 } }
assert(Motion.At(path, 5, 1)[1] == 5 and Motion.At(path, 5, 3)[1] == 5 and Motion.At(path, 5, 4)[1] == 0)
assert(Motion.At(path, 0, 3)[1] == 0 and Motion.At({ { 1, 2, 3 } }, 5, 3)[2] == 2)
local bent = Motion.At({ { 0, 0, 0 }, { 4, 0, 0 }, { 4, 0, 4 } }, 1, 6)
assert(bent[1] == 4 and bent[3] == 2, "a bent path follows its segments")
assert(Motion.Hits({ 0, 0, 0 }, 4, { 3, 0, 0 }, 1.5) and not Motion.Hits({ 0, 0, 0 }, 4, { 4, 0, 0 }, 1.5))

-- Rhythm of the sample: every stage timed at both speeds (faster is quicker), the ball makes Step1 hard,
-- the pickup is a novelty, and no alert fires.
local sample = rhythm(Sample)
assert(#sample.Stages == 3)
for _, stage in sample.Stages do
	assert(#stage.Runs == 2)
	local slow, fast = stage.Runs[1], stage.Runs[2]
	assert(slow.Speed == speeds.Slow and fast.Speed == speeds.Fast)
	assert(
		slow.Seconds > 2 and fast.Seconds < slow.Seconds,
		`stage {stage.Stage}: {slow.Seconds} / {fast.Seconds}`
	)
	assert(slow.Beats[1].At == 0 and slow.Beats[1].Kind == "rest" and slow.Beats[1].Why == "checkpoint")
	local final = slow.Beats[#slow.Beats]
	assert(final.Kind == "rest" and final.At == slow.Seconds, "a stage ends on a checkpoint or the finish")
end
local function beat(stage: number, label: string): Rhythm.Beat
	for _, entry in sample.Stages[stage].Runs[1].Beats do
		if entry.Label == label then
			return entry
		end
	end
	error(`no beat {label} in stage {stage}`)
end
assert(beat(1, "Step1").Kind == "hard" and beat(1, "Step1").Why == "near Ball", beat(1, "Step1").Why)
assert(string.find(sample.Stages[1].Runs[1].Beats[1].Novelty :: string, "moving Ball", 1, true))
assert(beat(2, "HazardDeck").Kind == "hard" and beat(2, "HazardDeck").Novelty == "hard, hazard HazardStrip")
assert(beat(3, "Pillar1").Why == "narrow landing, 16 studs squared")
assert(beat(3, "JumpBoost").Novelty == "pickup JumpBoost" and beat(3, "Finish").Why == "finish")
assert(#sample.Alerts == 0, table.concat(sample.Alerts, "\n"))
assert(
	has(sample.Lines, "Rhythm stage 1: ")
		and has(sample.Lines, "at slow speed 16")
		and has(sample.Lines, "at fast speed 24")
)

-- Alert fixtures. Two narrow pillars in one stage: two hard beats without a checkpoint.
local pillars = {
	Name = "Pillars",
	Stages = {
		{
			Platforms = {
				{ Name = "Start", Position = { 0, -0.5, 0 }, Size = { 10, 1, 10 } },
				{ Name = "P1", Position = { 0, -0.5, 9 }, Size = { 4, 1, 4 } },
				{ Name = "P2", Position = { 0, -0.5, 16 }, Size = { 4, 1, 4 } },
				{ Name = "End", Position = { 0, -0.5, 25 }, Size = { 10, 1, 10 } },
			},
		},
	},
}
local hard = rhythm(pillars)
assert(#hard.Alerts == 2, table.concat(hard.Alerts, "\n"))
assert(
	string.find(hard.Alerts[1], "stage 1 at speed 16: 2 hard beats without a checkpoint (P1, P2", 1, true),
	hard.Alerts[1]
)
assert(has(hard.Lines, "ALERT rhythm: stage 1 at speed 24: 2 hard beats"))
-- A long run of plain 3-stud jumps between mid-sized platforms: more than 20 s without novelty.
local long = {
	Name = "Long",
	Stages = { { Platforms = { { Name = "Start", Position = { 0, -0.5, 0 }, Size = { 10, 1, 10 } } } } },
}
local platforms = long.Stages[1].Platforms :: { any }
for index = 1, 40 do
	table.insert(
		platforms,
		{ Name = `Plain{index}`, Position = { 0, -0.5, 11 + (index - 1) * 9 }, Size = { 6, 1, 6 } }
	)
end
table.insert(
	platforms,
	{ Name = "End", Position = { 0, -0.5, 11 + 39 * 9 + 3 + 3 + 5 }, Size = { 10, 1, 10 } }
)
local dull = rhythm(long)
assert(dull.Stages[1].Runs[1].Seconds > Config.Rhythm.NoveltySeconds, `{dull.Stages[1].Runs[1].Seconds} s`)
assert(
	#dull.Alerts >= 1 and string.find(dull.Alerts[1], "s without novelty, Start to End (limit 20 s)", 1, true),
	dull.Alerts[1]
)
-- The thresholds are Config's: raising them silences both alerts.
local relaxed = table.clone(Config.Rhythm) :: any
relaxed.NoveltySeconds, relaxed.HardBeatsWithoutCheckpoint = 1000, 3
assert(#rhythm(long, relaxed).Alerts == 0 and #rhythm(pillars, relaxed).Alerts == 0)
local strict = table.clone(Config.Rhythm) :: any
strict.NarrowArea = 0
assert(#rhythm(pillars, strict).Alerts == 0, "NarrowArea decides the narrow landing")

-- level:prove reports the parts and the rhythm, and stays green on the sample.
local proved = process.exec("lune", {
	"run",
	"tools/platformer/prove.luau",
	"src/shared/Features/Platformer/Levels/Sample.luau",
	"build/test-plans/rhythm",
})
assert(proved.ok, proved.stdout .. proved.stderr)
for _, text in { "PART Ball", "PART JumpBoost", "Rhythm stage 3:", "ALERTS none" } do
	assert(string.find(proved.stdout, text, 1, true), `level:prove prints {text}:\n{proved.stdout}`)
end

print(
	"PASS platformer rhythm: ball and pickup checked, frozen and no-effect fixtures fail, live checks, rhythm and alerts"
)
return true
