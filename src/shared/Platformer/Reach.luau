--!strict
-- Offline jump check for a course's level data (tools/platformer/prove.luau, tests/platformer.luau).
-- The route is every platform in order, stage after stage; each step from one platform to the next is
-- measured edge to edge and judged against the stock character's jump. Pure: no instances.
--
-- Model: horizontal speed is WalkSpeed for the whole jump and the jump starts at the takeoff edge and
-- lands past the landing edge, so a gap within the range is reachable. Ceilings, moving platforms and
-- mid-air obstacles are not modelled: the Greybox playtest still covers those.

export type Platform = { Name: string, Position: { number }, Size: { number } }
export type Stage = { Platforms: { Platform }, Hazards: { Platform }? }
export type Level = { Name: string, Stages: { Stage } }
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
export type Report = { Ok: boolean, Jumps: { Jump }, Problems: { string }, Warnings: { string } }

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

function Reach.Check(level: Level, movement: Movement, comfort: number): Report
	local report: Report = { Ok = true, Jumps = {}, Problems = {}, Warnings = {} }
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
