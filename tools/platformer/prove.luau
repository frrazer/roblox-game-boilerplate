--!strict
-- Offline level-data check: proves every jump of a course reachable and draws its Plans.
--   pnpm run level:prove [level.luau] [out-dir] [--move <Platform>=dx,dy,dz]
-- Defaults: src/shared/Features/Platformer/Levels/Sample.luau into build/plans/<Name>.
-- Exits 1 when a jump is impossible, a platform is unusable, a moving part does not move or a pickup has no
-- effect; Tight jumps and rhythm alerts only warn. Also prints the rhythm report at both Tester speeds.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local Config = require("../../src/shared/Features/Platformer/Config")
local Reach = require("../../src/shared/Features/Platformer/Reach")
local Route = require("../../src/shared/Features/Platformer/Route")
local Rhythm = require("../../src/shared/Features/Platformer/Rhythm")
local Plans = require("./Plans")

-- `--move <Platform>=dx,dy,dz` proves the level with one platform moved (the Tester's out-of-reach fixture).
local positional, move = {}, nil
local index = 1
while index <= #process.args do
	local arg = process.args[index]
	if arg == "--move" then
		move = process.args[index + 1]
		index += 2
	else
		table.insert(positional, arg)
		index += 1
	end
end
local path = positional[1] or "src/shared/Features/Platformer/Levels/Sample.luau"
if not fs.isFile(path) then
	print(`No level file at {path}`)
	process.exit(1)
end
-- Level files are pure data (no requires), so they load without the engine.
local level = luau.load(fs.readFile(path), { debugName = path })() :: Reach.Level
if move then
	local name, dx, dy, dz = string.match(move, "^([%w_]+)=(%-?[%d.]+),(%-?[%d.]+),(%-?[%d.]+)$")
	if not name then
		print(`--move needs <Platform>=dx,dy,dz, got {move}`)
		process.exit(1)
	end
	level = Route.Moved(level, name :: string, { tonumber(dx) :: number, tonumber(dy) :: number, tonumber(dz) :: number })
	print(`Moved {name} by {dx}, {dy}, {dz}`)
end
local out = positional[2] or `build/plans/{level.Name}`

local report = Reach.Check(level, Config.Movement, Config.Comfort)
local movement = Config.Movement
print(
	string.format(
		"%s: %d stages, %d steps. Character: gravity %.1f, JumpPower %d, WalkSpeed %d -> apex %.2f, flat range %.2f",
		level.Name,
		#level.Stages,
		#report.Jumps,
		movement.Gravity,
		movement.JumpPower,
		movement.WalkSpeed,
		Reach.Apex(movement),
		Reach.Range(movement, 0) :: number
	)
)
for _, jump in report.Jumps do
	print(
		string.format(
			"  S%d %-12s -> %-12s gap %5.1f  rise %5.1f  range %s  %s",
			jump.Stage,
			jump.From,
			jump.To,
			jump.Gap,
			jump.Rise,
			if jump.Range then string.format("%5.1f", jump.Range) else "  -  ",
			string.upper(jump.Verdict)
		)
	)
end
for _, part in report.Parts do
	local detail
	if part.Kind == "Mover" and part.Mover then
		local mover = part.Mover
		detail = string.format(
			"moving ball, path %.1f studs at %g studs/s, kills on touch; modelled as its swept box (centre %g, %g, %g, size %g x %g x %g) the route keeps clear of",
			Reach.PathLength(mover.Path),
			mover.Speed,
			part.Box.Position[1],
			part.Box.Position[2],
			part.Box.Position[3],
			part.Box.Size[1],
			part.Box.Size[2],
			part.Box.Size[3]
		)
	elseif part.Pickup then
		detail = string.format(
			"pickup on %s, JumpPower %g for %g s; the proof keeps the base jump (the worst case)",
			part.Pickup.On,
			part.Pickup.JumpPower,
			part.Pickup.Seconds
		)
	end
	print(`  PART {part.Name} (stage {part.Stage}): {detail}{if part.Problem then " FAIL" else ""}`)
end
for _, warning in report.Warnings do
	print(`WARN tight: {warning}`)
end
for _, problem in report.Problems do
	print(`FAIL {problem}`)
end

local runs = {}
for _, name in { "Slow", "Fast" } do
	local speed = (Config.Tester.Speeds :: any)[name]
	local atSpeed = Reach.Check(level, Route.AtSpeed(movement, speed), Config.Comfort)
	table.insert(runs, { Name = name, Speed = speed, Plan = Route.Plan(level, atSpeed, Config.Tester, speed), Report = atSpeed })
end
local rhythm = Rhythm.Report(level, runs :: any, movement, Config.Rhythm)
for _, line in rhythm.Lines do
	print(line)
end
print(if #rhythm.Alerts == 0 then "ALERTS none" else `ALERTS {#rhythm.Alerts} (warnings, see above)`)

for _, file in Plans.Write(level, report, out) do
	print(`Plan: {file}`)
end
print(if report.Ok then "OK every jump is reachable" else "FAILED: fix the level data before the Greybox")
process.exit(if report.Ok then 0 else 1)
