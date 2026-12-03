--!strict
-- The platformer Tester, headless parts: the route it derives from the level data at both speeds, the
-- verdict it gives, the out-of-reach fixture failing both here and in `level:prove`, and a static guard that
-- the live driver and the stage-play scenarios use player inputs only.
local fs = require("@lune/fs")
local process = require("@lune/process")
local Config = require("../src/shared/Platformer/Config")
local Reach = require("../src/shared/Platformer/Reach")
local Route = require("../src/shared/Platformer/Route")
local Sample = require("../src/shared/Platformer/Levels/Sample")

local tester = Config.Tester
local speeds = tester.Speeds

local function plan(level: Route.Level, speed: number): Route.Plan
	local report = Reach.Check(level, Route.AtSpeed(Config.Movement, speed), Config.Comfort)
	return Route.Plan(level, report, tester, speed)
end

-- Both speeds are a player's: the base speed and the SpeedBoots speed.
assert(speeds.Slow == Config.Movement.WalkSpeed, "slow is the base walk speed")
-- feature: inventory
local boots = require("../src/shared/Config/ShopCatalog").ById.SpeedBoots
assert(boots and boots.Effect and speeds.Fast == boots.Effect.WalkSpeed, "fast is the SpeedBoots walk speed")
-- end feature: inventory
assert(speeds.Fast > speeds.Slow)
assert(
	(Reach.Range(Route.AtSpeed(Config.Movement, speeds.Fast), 0) :: number)
		> Reach.Range(Config.Movement, 0) :: number,
	"faster jumps reach farther"
)

-- The sample route at both speeds: every stage playable, legs owned by the stage whose checkpoint ends them.
local hazards = {}
for _, stage in Sample.Stages do
	for _, hazard in stage.Hazards or {} do
		table.insert(hazards, hazard)
	end
end
-- The route also keeps clear of every moving part's swept path (tests/platformer-rhythm.luau).
local zones = table.clone(hazards)
for _, part in Reach.Parts(Sample, Config.Movement) do
	if part.Kind == "Mover" then
		table.insert(zones, part.Box)
	end
end
for _, speed in { speeds.Slow, speeds.Fast } do
	local route = plan(Sample, speed)
	assert(route.Ok and #route.Stages == #Sample.Stages, `sample route at speed {speed} has problems`)
	local legs = 0
	for _, entry in route.Stages do
		legs += #entry.Legs
		local final = entry.Legs[#entry.Legs]
		if entry.Stage < #route.Stages then
			assert(final.Checkpoint == entry.Stage + 1, `stage {entry.Stage} ends on the next checkpoint`)
		else
			assert(final.Finish and final.To.Name == "Finish", "the last stage ends on the finish")
		end
		for _, leg in entry.Legs do
			assert(
				Route.Outside(leg.To, leg.Aim[1], leg.Aim[3], 0) == 0,
				`{leg.Label}: aim is on the landing`
			)
			if leg.Kind == "Jump" then
				local from = leg.From :: any
				local runUp = leg.RunUp :: { number }
				assert(
					Route.Outside(from, runUp[1], runUp[3], 0) == 0,
					`{leg.Label}: run-up is on the takeoff`
				)
			end
			for _, hazard in zones do
				for _, point in { leg.Aim, leg.RunUp } do
					local p = point :: { number }?
					if p then
						assert(
							Route.Outside(hazard, p[1], p[3], 0) >= tester.HazardClearance - 1e-9,
							`{leg.Label}: a route point is within {tester.HazardClearance} studs of {hazard.Name}`
						)
					end
				end
			end
		end
	end
	assert(legs == 17, `walk to the first pad, 15 steps and the pickup, got {legs}`)
	local first = route.Stages[1].Legs[1]
	assert(first.Kind == "Approach" and first.Checkpoint == 1 and first.To.Name == "Stage1Start")

	-- Headless verdict: every stage passes, the hazard and the ball the Tester avoids are owner tests.
	local verdict = Route.Judge(route, {}, false)
	assert(verdict.Ok, table.concat(verdict.Lines, "\n"))
	local owner = table.concat(verdict.OwnerTests, "\n")
	assert(#verdict.OwnerTests == 2 and string.find(owner, "HazardStrip", 1, true), owner)
	assert(string.find(owner, "stage 1: Ball kills on touch", 1, true), owner)
	assert(string.find(table.concat(verdict.Lines, "\n"), "owner test needed: stage 2", 1, true))
end

-- Moving one platform out of reach fails the route (at both speeds) and the offline check.
local fixture = tester.OutOfReach
local moved = Route.Moved(Sample, fixture.Platform, fixture.Offset)
assert(Sample.Stages[1].Platforms[4].Position[1] == 5, "Moved copies the level")
for _, speed in { speeds.Slow, speeds.Fast } do
	local report = Reach.Check(moved, Route.AtSpeed(Config.Movement, speed), Config.Comfort)
	assert(not report.Ok, `the moved platform is reachable at speed {speed}`)
	local route = plan(moved, speed)
	assert(not route.Ok)
	local verdict = Route.Judge(route, {}, false)
	assert(not verdict.Ok)
	assert(
		verdict.Stages[1].Status == "fail"
			and string.find(verdict.Stages[1].Reason, fixture.Platform, 1, true)
	)
	assert(verdict.Stages[2].Status == "not reached" and verdict.Stages[3].Status == "not reached")
end
assert(not pcall(Route.Moved, Sample, "Nowhere", { 0, 0, 0 }), "moving an unknown platform is an error")

-- Live outcomes: a refused stage names its failure, the ones after it are not reached, a missing one fails.
local route = plan(Sample, speeds.Slow)
local live = Route.Judge(route, {
	{ Stage = 1, Ok = true, Deaths = { "hazard HazardStrip on Bridge -> HazardDeck" } },
	{ Stage = 2, Ok = false, Kind = "UndesignedDeath", Detail = "fell below KillY (-30) on Rise1 -> Rise2" },
}, true)
assert(
	not live.Ok
		and live.Stages[1].Status == "pass"
		and string.find(live.Stages[1].Reason, "replayed", 1, true)
)
assert(
	live.Stages[2].Status == "fail" and string.find(live.Stages[2].Reason, "UndesignedDeath: fell", 1, true)
)
assert(live.Stages[3].Status == "not reached")
local missing = Route.Judge(route, { { Stage = 1, Ok = true } }, true)
assert(not missing.Ok and missing.Stages[2].Status == "fail" and missing.Stages[3].Status == "not reached")
local passed =
	Route.Judge(route, { { Stage = 1, Ok = true }, { Stage = 2, Ok = true }, { Stage = 3, Ok = true } }, true)
assert(passed.Ok and string.find(passed.Lines[1], "Stage 1 PASS at speed 16", 1, true), passed.Lines[1])

-- Deaths: a hazard is designed, a fall or anything else is not.
local strip = hazards[1]
assert(Route.Designed(Route.DeathCause({ 0, 0, 0 }, hazards, "HazardStrip", Config.KillY)))
assert(Route.Designed(Route.DeathCause({ -3, 9, 154 }, hazards, nil, Config.KillY)), strip.Name)
local fall = Route.DeathCause({ 0, -31, 120 }, hazards, nil, Config.KillY)
assert(not Route.Designed(fall) and string.find(fall, "KillY", 1, true))
assert(not Route.Designed(Route.DeathCause({ 0, 7, 120 }, hazards, nil, Config.KillY)))

-- What the Tester cannot play is an owner test: a tight jump, a part with fields it does not model.
local odd = {
	Name = "Odd",
	Stages = {
		{
			Platforms = {
				{ Name = "Start", Position = { 0, -0.5, 0 }, Size = { 6, 1, 6 } },
				{ Name = "Edge", Position = { 0, -0.5, 6 + 7.8 }, Size = { 6, 1, 6 } },
				{ Name = "Mover", Position = { 0, -0.5, 22 }, Size = { 6, 1, 6 }, Motion = { 0, 0, 4 } } :: any,
			},
		},
	},
}
local oddVerdict = Route.Judge(plan(odd, speeds.Slow), {}, false)
assert(oddVerdict.Ok and #oddVerdict.OwnerTests == 2, table.concat(oddVerdict.OwnerTests, "\n"))
assert(string.find(table.concat(oddVerdict.OwnerTests, "\n"), "Start -> Edge is tight", 1, true))
assert(string.find(table.concat(oddVerdict.OwnerTests, "\n"), 'Mover has "Motion"', 1, true))

-- level:prove with the fixture's move exits 1 on the moved jump; the sample alone passes (tests/platformer.luau).
local offset = fixture.Offset
local failing = process.exec("lune", {
	"run",
	"tools/platformer/prove.luau",
	"src/shared/Platformer/Levels/Sample.luau",
	"build/test-plans/out-of-reach",
	"--move",
	`{fixture.Platform}={offset[1]},{offset[2]},{offset[3]}`,
})
assert(not failing.ok, failing.stdout)
assert(string.find(failing.stdout, `Step2 -> {fixture.Platform}`, 1, true), failing.stdout)

-- Static guard: the live driver and every stage-play scenario move the character with inputs only.
local function code(text: string): string
	return (string.gsub(text, "%-%-[^\n]*", ""))
end
local harness = fs.readFile("tests/e2e/_harness.luau")
local driverStart = string.find(harness, "-- === Platformer Tester driver", 1, true)
local driverEnd = string.find(harness, "-- === end Platformer Tester driver", 1, true)
assert(driverStart and driverEnd and driverEnd > driverStart, "the harness has the Tester driver section")
local sources = { ["_harness.luau Tester driver"] = code(string.sub(harness, driverStart, driverEnd)) }
local scenarios = 0
for _, name in fs.readDir("tests/e2e") do
	if string.sub(name, 1, 11) == "stage-play-" then
		scenarios += 1
		local text = code(fs.readFile(`tests/e2e/{name}`))
		assert(
			string.find(text, "H.playCourse(", 1, true) or string.find(text, "H.testerRun(", 1, true),
			name
		)
		sources[name] = text
	end
end
assert(scenarios == 5, "stage-play-slow, -fast, -out-of-reach, -frozen-mover and -no-effect-pickup")
local BANNED = {
	{ "PivotTo", "a pivot" },
	{ "CFrame", "a CFrame" },
	{ "MoveTo", "MoveTo" },
	{ "Teleport", "a teleport" },
	{ "TranslateBy", "a translation" },
	{ "Velocity", "a velocity" },
	{ "ApplyImpulse", "an impulse" },
	{ "Anchored", "anchoring" },
	{ "SetAttribute", "a stage attribute write" },
	{ "PlatformerService", "the stage service" },
	{ ":Checkpoint%(", "a checkpoint call" },
	{ ":Finish%(", "a finish call" },
	{ "SendAsync", "a chat command" },
	{ "/stage", "a stage-skip command" },
	{ "/skip", "a stage-skip command" },
	{ "Position%s*[%+%-%*/]?=[^=]", "a position write" },
	{ "Health%s*[%+%-%*/]?=[^=]", "a health write" },
	{ "Parent%s*=[^=]", "a re-parent" },
}
for name, text in sources do
	for _, rule in BANNED do
		assert(
			not string.find(text, rule[1]),
			`{name} uses {rule[2]} ({rule[1]}): the Tester plays with inputs only`
		)
	end
end
local driver = sources["_harness.luau Tester driver"]
assert(string.find(driver, ":Move(input.direction, false)", 1, true), "the driver steers with Humanoid:Move")
assert(string.find(driver, ".Jump = input.jump", 1, true), "the driver jumps with Humanoid.Jump")

print(
	"PASS platformer tester: route at both speeds, verdicts, out-of-reach fixture, owner tests, inputs-only guard"
)
return true
