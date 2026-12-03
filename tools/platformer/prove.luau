--!strict
-- Offline level-data check: proves every jump of a course reachable and draws its Plans.
--   pnpm run level:prove [level.luau] [out-dir]
-- Defaults: src/shared/Platformer/Levels/Sample.luau into build/plans/<Name>.
-- Exits 1 when a jump is impossible or a platform is unusable; Tight jumps only warn.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local Config = require("../../src/shared/Platformer/Config")
local Reach = require("../../src/shared/Platformer/Reach")
local Plans = require("./Plans")

local path = process.args[1] or "src/shared/Platformer/Levels/Sample.luau"
if not fs.isFile(path) then
	print(`No level file at {path}`)
	process.exit(1)
end
-- Level files are pure data (no requires), so they load without the engine.
local level = luau.load(fs.readFile(path), { debugName = path })() :: Reach.Level
local out = process.args[2] or `build/plans/{level.Name}`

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
for _, warning in report.Warnings do
	print(`WARN tight: {warning}`)
end
for _, problem in report.Problems do
	print(`FAIL {problem}`)
end

for _, file in Plans.Write(level, report, out) do
	print(`Plan: {file}`)
end
print(if report.Ok then "OK every jump is reachable" else "FAILED: fix the level data before the Greybox")
process.exit(if report.Ok then 0 else 1)
