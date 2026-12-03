--!strict

-- Pure first-minute tutorial rules shared by TutorialService (authority) and its tests (docs/features/tutorial.md).
-- done is PlayerData.Tutorial: step id -> true, plus Done once the whole tutorial is finished.
local TutorialSteps = {}

TutorialSteps.Done = "Done"

-- The first step in order that is still open, or nil once the tutorial is finished. Steps done early count.
function TutorialSteps.Current<T>(done: { [string]: boolean }, steps: { T }): T?
	if done[TutorialSteps.Done] then
		return nil
	end
	for _, step in steps do
		if not done[(step :: any).Id] then
			return step
		end
	end
	return nil
end

-- The open step for this milestone, else nil (unknown, already done, or the tutorial is finished).
function TutorialSteps.Find<T>(done: { [string]: boolean }, steps: { T }, milestone: string): T?
	if done[TutorialSteps.Done] or done[milestone] then
		return nil
	end
	for _, step in steps do
		if (step :: any).Id == milestone then
			return step
		end
	end
	return nil
end

-- True once every step the server observes itself (no Client flag) is done: the Reward is earned. Client-reported
-- steps never count, so no client event can release the coins.
function TutorialSteps.Earned<T>(done: { [string]: boolean }, steps: { T }): boolean
	for _, step in steps do
		if not (step :: any).Client and not done[(step :: any).Id] then
			return false
		end
	end
	return true
end

export type Point = { X: number, Z: number }

-- Horizontal distance between two positions: falling or jumping on the spot is not walking.
function TutorialSteps.Walked(from: Point, to: Point): number
	return math.sqrt((to.X - from.X) ^ 2 + (to.Z - from.Z) ^ 2)
end

-- True when every pet copy the player owns already follows them (nothing left to equip).
function TutorialSteps.NeedsPet(pets: { Owned: { [string]: number }, Equipped: { string } }): boolean
	local owned = 0
	for _, copies in pets.Owned do
		owned += copies
	end
	return owned <= #pets.Equipped
end

return TutorialSteps
