--!strict
-- Platformer module, pure parts: stage progress rules, the offline jump check on the sample course and
-- on an impossible fixture, and the Plans the check draws (overview, top, side, with jump distances).
local fs = require("@lune/fs")
local process = require("@lune/process")
local Config = require("../../../src/shared/Features/Platformer/Config")
local Reach = require("../../../src/shared/Features/Platformer/Reach")
local Stages = require("../../../src/shared/Features/Platformer/Stages")
local Sample = require("../../../src/shared/Features/Platformer/Levels/Sample")
local Impossible = require("./_impossible")
local Plans = require("../../../tools/platformer/Plans")

local movement = Config.Movement

-- Jump physics for the stock character (gravity 196.2, JumpPower 50, WalkSpeed 16).
assert(math.abs(Reach.Apex(movement) - 6.37) < 0.01, "apex is v0^2 / 2g")
assert(math.abs((Reach.Range(movement, 0) :: number) - 8.15) < 0.02, "a flat jump covers speed * 2v0/g")
assert((Reach.Range(movement, 4) :: number) < (Reach.Range(movement, 0) :: number), "rising shortens a jump")
assert((Reach.Range(movement, -6) :: number) > (Reach.Range(movement, 0) :: number), "dropping lengthens it")
assert(Reach.Range(movement, 7) == nil, "a rise above the apex cannot be jumped")

-- Edge-to-edge gaps between platform tops.
local a = { Name = "A", Position = { 0, -0.5, 0 }, Size = { 4, 1, 4 } }
local b = { Name = "B", Position = { 0, 1.5, 9 }, Size = { 4, 1, 4 } }
local gap, rise = Reach.Gap(a, b)
assert(math.abs(gap - 5) < 1e-9 and math.abs(rise - 2) < 1e-9, "gap is measured between facing edges")
local c = { Name = "C", Position = { 7, -0.5, 7 }, Size = { 4, 1, 4 } }
assert(math.abs(Reach.Gap(a, c) - math.sqrt(18)) < 1e-9, "a diagonal gap is corner to corner")

-- The sample course: every jump is provably reachable.
local report = Reach.Check(Sample, movement, Config.Comfort)
assert(report.Ok, `sample course has problems: {table.concat(report.Problems, "; ")}`)
assert(#Sample.Stages >= 3, "the sample course has several stages")
local jumps = 0
for _, jump in report.Jumps do
	assert(jump.Verdict == "Walk" or jump.Verdict == "Jump", `{jump.From} -> {jump.To} is {jump.Verdict}`)
	if jump.Verdict == "Jump" then
		jumps += 1
	end
end
assert(jumps >= 10, "the sample course is mostly jumps")

-- The impossible fixture fails, naming the jump.
local bad = Reach.Check(Impossible, movement, Config.Comfort)
assert(not bad.Ok, "an impossible jump fails the check")
assert(bad.Jumps[1].Verdict == "Jump" and bad.Jumps[2].Verdict == "Impossible")
assert(string.find(bad.Problems[1], "Fine -> TooFar", 1, true), bad.Problems[1])

-- A tight jump (reachable, under the comfort margin) is reported but does not fail.
local tight = Reach.Check({
	Name = "Tight",
	Stages = {
		{
			Platforms = {
				{ Name = "Start", Position = { 0, -0.5, 0 }, Size = { 6, 1, 6 } },
				{ Name = "Edge", Position = { 0, -0.5, 6 + 7.8 }, Size = { 6, 1, 6 } },
			},
		},
	},
}, movement, Config.Comfort)
assert(tight.Ok and tight.Jumps[1].Verdict == "Tight" and #tight.Warnings == 1)

-- Platforms too small to stand on, and empty stages, are problems.
local small = Reach.Check({
	Name = "Small",
	Stages = {
		{ Platforms = { { Name = "Start", Position = { 0, 0, 0 }, Size = { 6, 1, 6 } } } },
		{ Platforms = { { Name = "Pin", Position = { 0, 0, 7 }, Size = { 1, 1, 1 } } } },
		{ Platforms = {} },
	},
}, movement, Config.Comfort)
assert(not small.Ok and #small.Problems == 2)

-- Stage progress: checkpoints advance one stage at a time, never back, never skipping.
assert(Stages.Reached(0, 1, 3) == 1, "the first checkpoint starts stage 1")
assert(Stages.Reached(1, 2, 3) == 2)
assert(Stages.Reached(2, 1, 3) == 2, "touching an earlier checkpoint keeps the current stage")
assert(Stages.Reached(1, 3, 3) == 1, "a checkpoint cannot be skipped")
assert(Stages.Reached(3, 4, 3) == 3 and Stages.Reached(0, 0, 3) == 0, "out of range is ignored")
local spawn = Stages.SpawnPoint(Sample, 2, Config.RespawnHeight) :: { number }
local start2 = Sample.Stages[2].Platforms[1]
assert(spawn[1] == start2.Position[1] and spawn[3] == start2.Position[3])
assert(spawn[2] == start2.Position[2] + start2.Size[2] / 2 + Config.RespawnHeight, "respawn above the pad")
assert(Stages.SpawnPoint(Sample, 0, 3) == nil, "no stage yet means the core spawn")

-- Plans are drawn from the level data: three SVG views with every jump's measured distance.
local out = "build/test-plans"
if fs.isDir(out) then
	fs.removeDir(out)
end
local files = Plans.Write(Sample, report, out)
assert(#files == 3)
for _, view in { "overview", "top", "side" } do
	local svg = fs.readFile(`{out}/{view}.svg`)
	assert(string.sub(svg, 1, 4) == "<svg", `{view} is an SVG`)
	for _, jump in report.Jumps do
		if jump.Verdict ~= "Walk" and view ~= "overview" then
			assert(string.find(svg, string.format("%.1f", jump.Gap), 1, true), `{view} labels {jump.From}`)
		end
	end
end

-- The command line check exits non-zero on the impossible fixture and zero on the sample.
local failing = process.exec(
	"lune",
	{ "run", "tools/platformer/prove.luau", "tests/Features/Platformer/_impossible.luau", `{out}/bad` }
)
assert(
	not failing.ok and string.find(failing.stdout, "IMPOSSIBLE", 1, true),
	failing.stdout .. failing.stderr
)
local passing = process.exec("lune", {
	"run",
	"tools/platformer/prove.luau",
	"src/shared/Features/Platformer/Levels/Sample.luau",
	`{out}/sample`,
})
assert(passing.ok, passing.stdout .. passing.stderr)
assert(fs.isFile(`{out}/sample/side.svg`))

-- The Plan angles have one home (Config.Plans): the overview Plan and the final-capture camera both read it.
assert(Config.Plans.Yaw == 20 and Config.Plans.Pitch == 35, "the Plan angles")
local plansSource = fs.readFile("tools/platformer/Plans.luau")
assert(
	string.find(plansSource, "math.rad(Config.Plans.Yaw), math.rad(Config.Plans.Pitch)", 1, true),
	"Plans reads Config.Plans"
)
local harnessSource = fs.readFile("tests/e2e/Platformer/_harness.luau")
assert(
	string.find(harnessSource, "math.rad(P.Config.Plans.Yaw), math.rad(P.Config.Plans.Pitch)", 1, true),
	"H.planCamera reads Config.Plans"
)
local finalSource = fs.readFile("tests/e2e/Platformer/level-final.luau")
for _, view in { "overview", "top", "side" } do
	assert(string.find(finalSource, `H.planCamera("{view}")`, 1, true), `level-final shoots {view}`)
	assert(string.find(finalSource, `--@ capture level-{view}`, 1, true), `level-final captures level-{view}`)
end

print(
	"PASS platformer: jump physics, sample course reachable, impossible fixture fails, stage rules, plans, Plan angles shared"
)
return true
