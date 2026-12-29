--!strict
-- A course with one jump no stock character can make: 11 studs across and 9 up.
-- Used by tests/Features/Platformer/platformer.luau to prove the offline check fails.
return {
	Name = "Impossible",
	Stages = {
		{
			Platforms = {
				{ Name = "Start", Position = { 0, -0.5, 0 }, Size = { 10, 1, 10 } },
				{ Name = "Fine", Position = { 0, 0.5, 10 }, Size = { 6, 1, 6 } },
				{ Name = "TooFar", Position = { 0, 9.5, 27 }, Size = { 6, 1, 6 } },
			},
		},
	},
}
