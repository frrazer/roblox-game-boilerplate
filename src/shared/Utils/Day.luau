--!strict

-- The UTC day everything daily shares: the streak, the quests and the shop's deal change together at midnight UTC. The
-- server passes os.time(), the client workspace:GetServerTimeNow().
local LENGTH = 86400

local Day = {}

-- The day's number.
function Day.Today(unixSeconds: number): number
	return unixSeconds // LENGTH
end

-- Whole seconds until the next day.
function Day.SecondsLeft(unixSeconds: number): number
	return LENGTH - math.floor(unixSeconds) % LENGTH
end

-- "05:09:07"
function Day.Clock(seconds: number): string
	return string.format("%02d:%02d:%02d", seconds // 3600, seconds // 60 % 60, seconds % 60)
end

return Day
