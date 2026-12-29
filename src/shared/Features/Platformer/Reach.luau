--!strict
-- Offline jump check for a course's level data (tools/platformer/prove.luau, tests/Features/Platformer/platformer.luau).
-- The route is every platform in order, stage after stage; each step from one platform to the next is
-- measured edge to edge and judged against the stock character's jump. Pure: no instances.
--
-- Model: horizontal speed is WalkSpeed for the whole jump and the jump starts at the takeoff edge and
-- lands past the landing edge, so a gap within the range is reachable. Ceilings, moving platforms and
-- mid-air obstacles are not modelled: the Greybox playtest still covers those.
-- Moving parts (Movers) are modelled conservatively as the box their whole path sweeps, a hazard zone the
-- route keeps clear of; pickups only ever raise JumpPower, so the base jump stays the worst case.

export type Platform = { Name: string, Position: { number }, Size: { number } }
-- A ball the server moves back and forth along Path (two or more { x, y, z } points) at Speed studs/s.
export type Mover = { Name: string, Size: { number }, Path: { { number } }, Speed: number }
-- A pickup sitting on top of the platform named On (of the same stage): touching it sets the character's
-- JumpPower for Seconds.
export type Pickup = { Name: string, On: string, Size: { number }, JumpPower: number, Seconds: number }
export type Stage = {
	Platforms: { Platform },
	Hazards: { Platform }?,
	Movers: { Mover }?,
	Pickups: { Pickup }?,
}
export type Level = { Name: string, Stages: { Stage } }
-- A moving part or pickup with its box (a mover's swept path, a pickup's place) and what is wrong with it.
export type Part = {
	Stage: number,
	Kind: "Mover" | "Pickup",
	Name: string,
	Box: Platform,
	Mover: Mover?,
	Pickup: Pickup?,
	Problem: string?,
}
export type Movement = {
	Gravity: number,
	JumpPower: number,
	WalkSpeed: number,
	AutoStep: number,
	MinStand: number,
}
-- Walk: no gap and a step-sized rise. Jump: comfortable. Tight: reachable but beyond the comfort share.
export type Verdict = "Walk" | "Jump" | "Tight" | "Impossible"
export type Jump = {
	Stage: number,
	From: string,
	To: string,
	Gap: number,
	Rise: number,
	-- Longest gap the character covers at this rise (nil when the rise is above the apex).
	Range: number?,
	Verdict: Verdict,
	-- Facing points on the two tops, { x, y, z }, where the measured gap starts and ends.
	Takeoff: { number },
	Landing: { number },
}
export type Report = {
	Ok: boolean,
	Jumps: { Jump },
	Problems: { string },
	Warnings: { string },
	Parts: { Part },
}

local Reach = {}

function Reach.Apex(movement: Movement): number
	return movement.JumpPower ^ 2 / (2 * movement.Gravity)
end

-- Horizontal distance covered by a jump that lands `rise` studs higher (negative: lower), or nil when
-- that height cannot be gained. Descending root of 0.5*g*t^2 - v0*t + rise = 0.
function Reach.Range(movement: Movement, rise: number): number?
	local v0, g = movement.JumpPower, movement.Gravity
	local discriminant = v0 * v0 - 2 * g * rise
	if discriminant < 0 then
		return nil
	end
	return movement.WalkSpeed * (v0 + math.sqrt(discriminant)) / g
end

local function top(platform: Platform): number
	return platform.Position[2] + platform.Size[2] / 2
end

-- Facing edge coordinates of two intervals on one axis: equal (the overlap's middle) when they overlap.
local function facing(centreA: number, sizeA: number, centreB: number, sizeB: number): (number, number)
	local loA, hiA = centreA - sizeA / 2, centreA + sizeA / 2
	local loB, hiB = centreB - sizeB / 2, centreB + sizeB / 2
	if hiA < loB then
		return hiA, loB
	elseif hiB < loA then
		return loA, hiB
	end
	local middle = (math.max(loA, loB) + math.min(hiA, hiB)) / 2
	return middle, middle
end

-- Edge-to-edge horizontal gap and the rise between two platform tops, plus the two facing points.
function Reach.Gap(from: Platform, to: Platform): (number, number, { number }, { number })
	local ax, bx = facing(from.Position[1], from.Size[1], to.Position[1], to.Size[1])
	local az, bz = facing(from.Position[3], from.Size[3], to.Position[3], to.Size[3])
	local fromTop, toTop = top(from), top(to)
	return math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2), toTop - fromTop, { ax, fromTop, az }, { bx, toTop, bz }
end

local function judge(movement: Movement, comfort: number, gap: number, rise: number): (Verdict, number?)
	local range = Reach.Range(movement, rise)
	if gap < 0.05 and rise <= movement.AutoStep then
		return "Walk", range
	elseif not range then
		return "Impossible", nil
	elseif gap > range then
		return "Impossible", range
	elseif gap > range * comfort or rise > Reach.Apex(movement) * comfort then
		return "Tight", range
	end
	return "Jump", range
end

-- Length of a polyline path, in studs.
function Reach.PathLength(path: { { number } }): number
	local length = 0
	for index = 2, #path do
		local a, b = path[index - 1], path[index]
		length += math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2 + (b[3] - a[3]) ^ 2)
	end
	return length
end

-- The box a mover's whole path sweeps: every point of the path, grown by the mover's size.
function Reach.Swept(mover: Mover): Platform
	local low, high = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for _, point in mover.Path do
		for axis = 1, 3 do
			low[axis] = math.min(low[axis], point[axis] - mover.Size[axis] / 2)
			high[axis] = math.max(high[axis], point[axis] + mover.Size[axis] / 2)
		end
	end
	if #mover.Path == 0 then
		return { Name = mover.Name, Position = { 0, 0, 0 }, Size = table.clone(mover.Size) }
	end
	return {
		Name = mover.Name,
		Position = { (low[1] + high[1]) / 2, (low[2] + high[2]) / 2, (low[3] + high[3]) / 2 },
		Size = { high[1] - low[1], high[2] - low[2], high[3] - low[3] },
	}
end

-- Every moving part and pickup of the level with its box, and a problem when it would not move or would
-- have no effect on the character (`movement` is the base character).
function Reach.Parts(level: Level, movement: Movement): { Part }
	local parts: { Part } = {}
	for index, stage in level.Stages do
		for _, mover in (stage.Movers or {}) :: { Mover } do
			local problem = nil
			if #mover.Path < 2 or Reach.PathLength(mover.Path) < 0.05 then
				problem = `{mover.Name} has no path to move along`
			elseif mover.Speed <= 0 then
				problem = `{mover.Name} does not move (Speed {mover.Speed})`
			end
			table.insert(parts, {
				Stage = index,
				Kind = "Mover",
				Name = mover.Name,
				Box = Reach.Swept(mover),
				Mover = mover,
				Problem = problem,
			})
		end
		for _, pickup in (stage.Pickups or {}) :: { Pickup } do
			local on: Platform? = nil
			for _, platform in stage.Platforms do
				if platform.Name == pickup.On then
					on = platform
				end
			end
			local problem = nil
			local position = { 0, 0, 0 }
			if on then
				position = { on.Position[1], top(on) + pickup.Size[2] / 2, on.Position[3] }
			else
				problem = `{pickup.Name} sits on {pickup.On}, which is not a platform of stage {index}`
			end
			if not problem and pickup.JumpPower <= movement.JumpPower then
				problem =
					`{pickup.Name} has no effect: JumpPower {pickup.JumpPower} is not above the base {movement.JumpPower}`
			elseif not problem and pickup.Seconds <= 0 then
				problem = `{pickup.Name} has no effect: it lasts {pickup.Seconds} s`
			end
			table.insert(parts, {
				Stage = index,
				Kind = "Pickup",
				Name = pickup.Name,
				Box = { Name = pickup.Name, Position = position, Size = table.clone(pickup.Size) },
				Pickup = pickup,
				Problem = problem,
			})
		end
	end
	return parts
end

function Reach.Check(level: Level, movement: Movement, comfort: number): Report
	local report: Report =
		{ Ok = true, Jumps = {}, Problems = {}, Warnings = {}, Parts = Reach.Parts(level, movement) }
	for _, part in report.Parts do
		if part.Problem then
			table.insert(report.Problems, part.Problem)
		end
	end
	local previous: Platform? = nil
	for index, stage in level.Stages do
		if #stage.Platforms == 0 then
			table.insert(report.Problems, `stage {index} has no platforms (its first one is its checkpoint)`)
		end
		for _, platform in stage.Platforms do
			if math.min(platform.Size[1], platform.Size[3]) < movement.MinStand then
				table.insert(
					report.Problems,
					`{platform.Name} is narrower than {movement.MinStand} studs: nowhere to stand`
				)
			end
			if previous then
				local gap, rise, takeoff, landing = Reach.Gap(previous, platform)
				local verdict, range = judge(movement, comfort, gap, rise)
				table.insert(report.Jumps, {
					Stage = index,
					From = previous.Name,
					To = platform.Name,
					Gap = gap,
					Rise = rise,
					Range = range,
					Verdict = verdict :: Verdict,
					Takeoff = takeoff,
					Landing = landing,
				})
				local line = string.format(
					"%s -> %s: gap %.1f, rise %.1f, range %s",
					previous.Name,
					platform.Name,
					gap,
					rise,
					if range then string.format("%.1f", range) else "none (above the apex)"
				)
				if verdict == "Impossible" then
					table.insert(report.Problems, line)
				elseif verdict == "Tight" then
					table.insert(report.Warnings, line)
				end
			end
			previous = platform
		end
	end
	report.Ok = #report.Problems == 0
	return report
end

return Reach
