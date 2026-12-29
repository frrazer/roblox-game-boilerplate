--!strict

-- Pure follow geometry for PetController, tested in tests/Features/Pets/pets.luau. Offsets are studs in the player's frame:
-- +X to the player's right, +Z behind them (a CFrame looks along -Z).
local Follow = {}

type Settings = {
	Distance: number,
	Spacing: number,
	PerRow: number,
	Smoothing: number,
	Teleport: number,
}

-- Slot of pet `index` among `count` followers: rows of PerRow behind the player, each row centred.
function Follow.Slot(index: number, count: number, follow: Settings): (number, number)
	local row = (index - 1) // follow.PerRow
	local inRow = math.min(follow.PerRow, count - row * follow.PerRow)
	local column = (index - 1) % follow.PerRow
	local x = (column - (inRow - 1) / 2) * follow.Spacing
	return x, follow.Distance + row * follow.Spacing
end

-- Share of the remaining distance to cover this frame: frame-rate independent exponential smoothing.
function Follow.Alpha(dt: number, rate: number): number
	return 1 - math.exp(-rate * math.max(dt, 0))
end

-- Too far to glide (respawn, teleport): jump straight to the slot.
function Follow.Snap(distance: number, follow: Settings): boolean
	return distance > follow.Teleport
end

return Follow
