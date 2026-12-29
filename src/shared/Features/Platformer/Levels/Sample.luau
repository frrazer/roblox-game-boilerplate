--!strict
-- Sample course: three stages off the +Z edge of the starter baseplate, over the void.
-- Level data is the single source: PlatformerService builds the Greybox from it and
-- `pnpm run level:prove` proves every jump and draws the Plans from it (docs/features/platformer.md).
--
-- Each platform is a box: Position is its centre { x, y, z }, Size its extents, in studs. The route is the
-- platforms in order, stage after stage; a stage's first platform is its checkpoint (start pad) and the
-- last platform of the last stage is the finish. Hazards kill on touch and are not on the route.
-- Movers are balls the server moves back and forth along Path at Speed studs/s; they kill on touch.
-- Pickups sit on top of the platform named On; touching one sets the character's JumpPower for Seconds.
-- Pure data: no requires, so the offline tools can load it.

type Box = { Name: string, Position: { number }, Size: { number } }
type Mover = { Name: string, Size: { number }, Path: { { number } }, Speed: number }
type Pickup = { Name: string, On: string, Size: { number }, JumpPower: number, Seconds: number }
type Stage = { Platforms: { Box }, Hazards: { Box }?, Movers: { Mover }?, Pickups: { Pickup }? }

local level: { Name: string, Stages: { Stage } } = {
	Name = "Sample",
	Stages = {
		{
			Platforms = {
				{ Name = "Stage1Start", Position = { 0, -0.5, 70 }, Size = { 12, 1, 12 } },
				{ Name = "Step1", Position = { 0, 1, 82 }, Size = { 6, 1, 6 } },
				{ Name = "Step2", Position = { 5, 2.5, 91 }, Size = { 6, 1, 6 } },
				{ Name = "Step3", Position = { 5, 4, 101 }, Size = { 6, 1, 6 } },
				{ Name = "Step4", Position = { 0, 5.5, 111 }, Size = { 6, 1, 6 } },
			},
			Movers = {
				{
					Name = "Ball",
					Size = { 4, 4, 4 },
					Path = { { -6, 2.5, 80 }, { -6, 2.5, 100 } },
					Speed = 8,
				},
			},
		},
		{
			Platforms = {
				{ Name = "Stage2Start", Position = { 0, 6.5, 123 }, Size = { 10, 1, 10 } },
				{ Name = "Bridge", Position = { 0, 6.5, 138 }, Size = { 4, 1, 14 } },
				{ Name = "HazardDeck", Position = { 0, 6.5, 154 }, Size = { 12, 1, 8 } },
				{ Name = "Rise1", Position = { 4, 8.5, 165 }, Size = { 6, 1, 6 } },
				{ Name = "Rise2", Position = { 4, 10.5, 175 }, Size = { 6, 1, 6 } },
			},
			Hazards = {
				{ Name = "HazardStrip", Position = { -3, 7.1, 154 }, Size = { 6, 0.2, 8 } },
			},
		},
		{
			Platforms = {
				{ Name = "Stage3Start", Position = { 0, 11.5, 187 }, Size = { 10, 1, 10 } },
				{ Name = "Ledge", Position = { -6, 11.5, 198 }, Size = { 5, 1, 5 } },
				{ Name = "Pillar1", Position = { -6, 12.5, 207 }, Size = { 4, 1, 4 } },
				{ Name = "Pillar2", Position = { 2, 12.5, 207 }, Size = { 5, 1, 5 } },
				{ Name = "Pillar3", Position = { 10, 13.5, 212 }, Size = { 5, 1, 5 } },
				{ Name = "Finish", Position = { 10, 13.5, 224 }, Size = { 10, 1, 10 } },
			},
			Pickups = {
				{ Name = "JumpBoost", On = "Stage3Start", Size = { 3, 3, 3 }, JumpPower = 56, Seconds = 5 },
			},
		},
	},
}

return level
