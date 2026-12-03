--!strict

-- Pure daily quest rules shared by QuestService (authority) and the Quests screen (display). A state belongs to
-- one UTC day: on the next day it reads as fresh, so progress and claims reset without a timer.
export type Quest = { Id: string, Kind: string, Goal: number, Reward: number, Title: string, Icon: string }
export type State = { Day: number, Progress: { [string]: number }, Claimed: { [string]: boolean } }
export type Entry = { Quest: Quest, Progress: number, Goal: number, Done: boolean, Claimed: boolean }

local DAY = 86400

local DailyQuests = {}

-- UTC day number; the server passes os.time(), the client workspace:GetServerTimeNow().
function DailyQuests.Today(unixSeconds: number): number
	return unixSeconds // DAY
end

-- Seconds until the next daily reset.
function DailyQuests.SecondsLeft(unixSeconds: number): number
	return DAY - unixSeconds % DAY
end

-- Today's state: the saved one if it is from today, else a fresh one.
function DailyQuests.Current(state: State?, today: number): State
	if state and state.Day == today then
		return state
	end
	return { Day = today, Progress = {}, Claimed = {} }
end

local function copy(state: State): State
	return { Day = state.Day, Progress = table.clone(state.Progress), Claimed = table.clone(state.Claimed) }
end

-- Adds `amount` to every unfinished quest of `kind`. Returns the new state (the same table when nothing changed)
-- and the quests this call completed.
function DailyQuests.Advance(
	state: State?,
	today: number,
	quests: { Quest },
	kind: string,
	amount: number
): (State, { Quest })
	local current = DailyQuests.Current(state, today)
	local completed: { Quest } = {}
	if amount ~= amount or amount < 1 or amount % 1 ~= 0 or amount == math.huge then
		return current, completed
	end
	local nextState: State? = nil
	for _, quest in quests do
		local progress = current.Progress[quest.Id] or 0
		if quest.Kind == kind and progress < quest.Goal then
			nextState = nextState or copy(current)
			local reached = math.min(progress + amount, quest.Goal);
			(nextState :: State).Progress[quest.Id] = reached
			if reached >= quest.Goal then
				table.insert(completed, quest)
			end
		end
	end
	return nextState or current, completed
end

-- Claims a completed, unclaimed quest of today. Returns the new state and the quest, or nil.
function DailyQuests.Claim(state: State?, today: number, quests: { Quest }, id: string): (State?, Quest?)
	local current = DailyQuests.Current(state, today)
	for _, quest in quests do
		if quest.Id == id then
			if (current.Progress[id] or 0) < quest.Goal or current.Claimed[id] then
				return nil, nil
			end
			local nextState = copy(current)
			nextState.Claimed[id] = true
			return nextState, quest
		end
	end
	return nil, nil
end

-- What the screen shows: one entry per quest, in config order.
function DailyQuests.View(state: State?, today: number, quests: { Quest }): { Entry }
	local current = DailyQuests.Current(state, today)
	local entries: { Entry } = {}
	for _, quest in quests do
		local progress = current.Progress[quest.Id] or 0
		table.insert(entries, {
			Quest = quest,
			Progress = progress,
			Goal = quest.Goal,
			Done = progress >= quest.Goal,
			Claimed = current.Claimed[quest.Id] == true,
		})
	end
	return entries
end

return DailyQuests
