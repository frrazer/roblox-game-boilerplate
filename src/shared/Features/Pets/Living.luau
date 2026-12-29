--!strict

-- Living pets (docs/features/pets.md, Nothing static): the idle motion and the reaction PetController plays,
-- and the liveness check tests/Features/Pets/pets-living.luau runs on Pets.Config. Pure, no instances. Amplitudes in the
-- config are studs and degrees; the curves return studs and radians. Speeds are cycles per second.
local Living = {}

export type Idle = {
	Bob: number, -- studs up and down
	BobSpeed: number,
	Sway: number, -- degrees of side-to-side roll (a breathing rock)
	SwaySpeed: number,
	Wag: number, -- degrees each way for the part named WagPart (a tail), about its Pivot attachment's up axis
	WagSpeed: number,
	WagPart: string,
}
export type React = {
	Hop: number, -- studs at the top of the hop
	Spin: number, -- turns about the up axis during the hop
	Duration: number, -- seconds
}
export type Motion = { Idle: Idle?, React: React? }
type Config = { Pets: { [string]: any }, Motion: { [string]: Motion } }

local TAU = 2 * math.pi

local function wave(time: number, speed: number, amplitude: number, phase: number): number
	return amplitude * math.sin((time * speed + phase) * TAU)
end

-- Idle pose offsets at `time` for the pet in slot `index` (slots are out of step with their neighbours).
function Living.Idle(time: number, index: number, idle: Idle): (number, number, number)
	local phase = index * 0.31
	return wave(time, idle.BobSpeed, idle.Bob, phase),
		wave(time, idle.SwaySpeed, math.rad(idle.Sway), phase + 0.25),
		wave(time, idle.WagSpeed, math.rad(idle.Wag), phase)
end

-- True when at least one idle channel has both an amplitude and a speed.
function Living.Moves(idle: Idle?): boolean
	if not idle then
		return false
	end
	return (idle.Bob ~= 0 and idle.BobSpeed > 0)
		or (idle.Sway ~= 0 and idle.SwaySpeed > 0)
		or (idle.Wag ~= 0 and idle.WagSpeed > 0)
end

-- Reaction pose `elapsed` seconds after it started: hop height, spin angle, and whether it is over (the pose is
-- then back to rest). A parabolic hop and an eased full spin, landing facing ahead.
function Living.React(elapsed: number, react: React): (number, number, boolean)
	if elapsed < 0 then
		return 0, 0, false
	elseif elapsed > react.Duration then
		return 0, 0, true
	end
	local t = elapsed / react.Duration
	local eased = t * t * (3 - 2 * t)
	return react.Hop * 4 * t * (1 - t), react.Spin * TAU * eased, t >= 1
end

-- Every pet says whether it is living; a living pet needs an idle motion that moves and a reaction that hops or
-- spins over a positive duration. Returns one line per problem (empty when the config is fine).
function Living.Problems(config: Config): { string }
	local problems = {}
	local ids = {}
	for id in config.Pets do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		local pet = config.Pets[id]
		if type(pet.Living) ~= "boolean" then
			table.insert(problems, `{id}: Living is not set (true for a creature, false for an object)`)
			continue
		elseif not pet.Living then
			continue
		end
		local motion = config.Motion[pet.Model]
		if not motion then
			table.insert(problems, `{id}: living but model {pet.Model} has no idle motion (no Motion entry)`)
			continue
		elseif not Living.Moves(motion.Idle) then
			table.insert(problems, `{id}: living but model {pet.Model} has no idle motion`)
		end
		local react = motion.React
		if not react or react.Duration <= 0 or (react.Hop <= 0 and react.Spin == 0) then
			table.insert(problems, `{id}: living but model {pet.Model} has no reaction`)
		end
	end
	return problems
end

return Living
