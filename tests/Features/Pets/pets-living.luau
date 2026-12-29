--!strict
-- Living pets (src/shared/Features/Pets/Living.luau) headless: idle curves stay in range and move, the reaction hops and
-- spins once then ends, and the liveness check fails a pet flagged living that has no idle motion (or no
-- reaction), so nothing living ships static. The shipped config must pass it.
local Living = require("../../../src/shared/Features/Pets/Living")
local Config = require("../../../src/shared/Features/Pets/Config")

local idle =
	{ Bob = 0.3, BobSpeed = 0.8, Sway = 6, SwaySpeed = 0.5, Wag = 25, WagSpeed = 2, WagPart = "Tail" }
local react = { Hop = 1.5, Spin = 1, Duration = 0.6 }

-- Idle: every channel stays within its amplitude, covers most of it over a few cycles, and slots are out of step.
do
	local lowBob, highBob, highSway, highWag = math.huge, -math.huge, 0, 0
	for step = 0, 400 do
		local bob, sway, wag = Living.Idle(step / 50, 1, idle)
		lowBob, highBob = math.min(lowBob, bob), math.max(highBob, bob)
		highSway = math.max(highSway, math.abs(sway))
		highWag = math.max(highWag, math.abs(wag))
	end
	assert(
		highBob <= idle.Bob + 1e-9 and lowBob >= -idle.Bob - 1e-9 and highBob - lowBob > idle.Bob,
		"bob range"
	)
	assert(highSway <= math.rad(idle.Sway) + 1e-9 and highSway > math.rad(idle.Sway) * 0.9, "sway range")
	assert(highWag <= math.rad(idle.Wag) + 1e-9 and highWag > math.rad(idle.Wag) * 0.9, "wag range")
	local a = Living.Idle(0.3, 1, idle)
	local b = Living.Idle(0.3, 2, idle)
	assert(a ~= b, "pets bob out of step")
	local still = { Bob = 0, BobSpeed = 0, Sway = 0, SwaySpeed = 0, Wag = 0, WagSpeed = 0, WagPart = "Tail" }
	local bob, sway, wag = Living.Idle(1.7, 1, still)
	assert(bob == 0 and sway == 0 and wag == 0)
end

-- Moves: an idle with no amplitude or no speed on every channel is static.
do
	assert(Living.Moves(idle))
	assert(not Living.Moves(nil))
	local function idleWith(bob: number, sway: number, wag: number, speed: number)
		return {
			Bob = bob,
			BobSpeed = speed,
			Sway = sway,
			SwaySpeed = speed,
			Wag = wag,
			WagSpeed = speed,
			WagPart = "Tail",
		}
	end
	assert(not Living.Moves(idleWith(0, 0, 0, 1)), "no amplitude")
	assert(not Living.Moves(idleWith(1, 5, 9, 0)), "no speed")
	assert(Living.Moves(idleWith(0, 0, 9, 1)), "a wag alone is alive")
end

-- Reaction: starts and ends on the ground facing ahead, peaks mid-way, a full spin, then reports done.
do
	local hop0, spin0, done0 = Living.React(0, react)
	assert(hop0 == 0 and spin0 == 0 and not done0)
	local hopMid = Living.React(react.Duration / 2, react)
	assert(math.abs(hopMid - react.Hop) < 1e-9, "the hop peaks half-way")
	local peak = 0
	local lastSpin = 0
	for step = 0, 60 do
		local hop, spin = Living.React(step / 60 * react.Duration, react)
		assert(hop >= 0 and hop <= react.Hop + 1e-9)
		assert(spin >= lastSpin - 1e-9, "the spin never turns back")
		peak, lastSpin = math.max(peak, hop), spin
	end
	assert(peak > react.Hop * 0.95)
	local hopEnd, spinEnd, doneEnd = Living.React(react.Duration, react)
	assert(math.abs(hopEnd) < 1e-9 and math.abs(spinEnd - 2 * math.pi) < 1e-9 and doneEnd)
	local hopLate, spinLate, doneLate = Living.React(5, react)
	assert(hopLate == 0 and spinLate == 0 and doneLate, "after the reaction the pose is back to rest")
	local _, _, doneNeg = Living.React(-1, react)
	assert(not doneNeg)
end

-- The liveness check: a living pet with no idle motion, a static idle or no reaction fails; non-living pets
-- need nothing; every pet must say whether it is living.
do
	local motion = { Idle = idle, React = react }
	local function config(pets: { [string]: any }, motions: { [string]: any })
		return { Pets = pets, Motion = motions }
	end
	assert(#Living.Problems(config({ Pup = { Model = "Pup", Living = true } }, { Pup = motion })) == 0)
	local missing = Living.Problems(config({ Pup = { Model = "Pup", Living = true } }, {}))
	assert(
		#missing == 1 and string.find(missing[1], "Pup", 1, true) and string.find(missing[1], "idle", 1, true)
	)
	local static = {
		Idle = { Bob = 0, BobSpeed = 0, Sway = 0, SwaySpeed = 0, Wag = 0, WagSpeed = 0, WagPart = "Tail" },
		React = react,
	}
	assert(#Living.Problems(config({ Pup = { Model = "Pup", Living = true } }, { Pup = static })) == 1)
	local noIdle = { React = react }
	assert(#Living.Problems(config({ Pup = { Model = "Pup", Living = true } }, { Pup = noIdle })) == 1)
	local noReact = { Idle = idle }
	local problems = Living.Problems(config({ Pup = { Model = "Pup", Living = true } }, { Pup = noReact }))
	assert(#problems == 1 and string.find(problems[1], "reaction", 1, true))
	local flat = { Idle = idle, React = { Hop = 0, Spin = 0, Duration = 0.5 } }
	assert(#Living.Problems(config({ Pup = { Model = "Pup", Living = true } }, { Pup = flat })) == 1)
	local instant = { Idle = idle, React = { Hop = 1, Spin = 1, Duration = 0 } }
	assert(#Living.Problems(config({ Pup = { Model = "Pup", Living = true } }, { Pup = instant })) == 1)
	assert(#Living.Problems(config({ Rock = { Model = "Rock", Living = false } }, {})) == 0)
	local unset = Living.Problems(config({ Rock = { Model = "Rock" } }, {}))
	assert(#unset == 1 and string.find(unset[1], "Living", 1, true))
end

-- The shipped config: every pet passes, and the starter pet is living.
do
	local problems = Living.Problems(Config)
	assert(#problems == 0, table.concat(problems, "; "))
	assert(Config.StarterPet == "" or Config.Pets[Config.StarterPet].Living, "the starter pet is living")
end

print("PASS pets-living: idle range, reaction hop and spin, liveness check fails static living pets")
return true
