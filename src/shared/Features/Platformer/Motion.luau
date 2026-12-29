--!strict
-- Where a moving part is: level data Movers go back and forth along their Path at Speed studs/s.
-- Pure: no instances, no requires. PlatformerService drives the Greybox part from it every Heartbeat.

local Motion = {}

local function distance(a: { number }, b: { number }): number
	return math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2 + (b[3] - a[3]) ^ 2)
end

-- The point `elapsed` seconds into a ping-pong along `path` (first point at 0). A path with no length or a
-- speed of 0 stays at its first point.
function Motion.At(path: { { number } }, speed: number, elapsed: number): { number }
	local length = 0
	for index = 2, #path do
		length += distance(path[index - 1], path[index])
	end
	local first = path[1]
	if length < 1e-6 or speed <= 0 then
		return { first[1], first[2], first[3] }
	end
	local travelled = (speed * elapsed) % (2 * length)
	if travelled > length then
		travelled = 2 * length - travelled
	end
	for index = 2, #path do
		local a, b = path[index - 1], path[index]
		local segment = distance(a, b)
		if travelled <= segment or index == #path then
			local t = if segment > 0 then math.min(travelled / segment, 1) else 0
			return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
		end
		travelled -= segment
	end
	return { first[1], first[2], first[3] }
end

-- True when `point` is within a ball of `diameter` at `centre`, grown by `reach` studs.
function Motion.Hits(centre: { number }, diameter: number, point: { number }, reach: number): boolean
	return distance(centre, point) <= diameter / 2 + reach
end

return Motion
