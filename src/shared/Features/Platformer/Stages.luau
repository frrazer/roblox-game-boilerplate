--!strict
-- Pure stage progress rules. A stage starts on its first platform (its checkpoint); a player's current
-- stage only ever moves forward one at a time, and the respawn point is the start of the current stage.

-- Same shape as Reach.Level (kept here so this module has no requires and loads in Lune).
type Box = { Name: string, Position: { number }, Size: { number } }
export type Level = {
	Name: string,
	Stages: { { Platforms: { Box }, Hazards: { Box }?, Movers: { any }?, Pickups: { any }? } },
}

local Stages = {}

-- The current stage after touching the checkpoint of stage `touched`, out of `count` stages.
function Stages.Reached(current: number, touched: number, count: number): number
	if touched == current + 1 and touched <= count then
		return touched
	end
	return current
end

-- Where a character of stage `stage` respawns: above the centre of that stage's start pad.
-- Nil before the first checkpoint, so Roblox's own spawn is used.
function Stages.SpawnPoint(level: Level, stage: number, height: number): { number }?
	local entry = level.Stages[stage]
	local pad = entry and entry.Platforms[1]
	if not pad then
		return nil
	end
	return { pad.Position[1], pad.Position[2] + pad.Size[2] / 2 + height, pad.Position[3] }
end

return Stages
