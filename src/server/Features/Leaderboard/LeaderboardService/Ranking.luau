--!strict

-- Pure ranking rules of the global top list, tested in tests/Features/Leaderboard/leaderboard.luau.
local Ranking = {}

export type Entry = { UserId: number, Name: string, Value: number }
export type Ranked = { UserId: number, Name: string, Value: number, Rank: number }

local function valid(entry: Entry): boolean
	local value = entry.Value
	return type(entry.UserId) == "number"
		and type(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

-- Live entries replace stored ones for the same user (they are fresher); entries without a finite numeric value
-- are dropped. Highest first, ties by UserId so every server shows the same order (a tie across the cut keeps
-- the lower UserId); at most size entries.
function Ranking.Merge(stored: { Entry }, live: { Entry }, size: number): { Entry }
	local byUser: { [number]: Entry } = {}
	for _, source in { stored, live } do
		for _, entry in source do
			if valid(entry) then
				byUser[entry.UserId] = entry
			end
		end
	end
	local list: { Entry } = {}
	for _, entry in byUser do
		table.insert(list, entry)
	end
	table.sort(list, function(a, b)
		if a.Value ~= b.Value then
			return a.Value > b.Value
		end
		return a.UserId < b.UserId
	end)
	while #list > math.max(size, 0) do
		table.remove(list)
	end
	return list
end

-- Competition ranks over a Merge result: equal values share a rank and the next value takes its position
-- (1, 2, 2, 4).
function Ranking.Rank(list: { Entry }): { Ranked }
	local ranked: { Ranked } = {}
	for index, entry in list do
		local previous = ranked[index - 1]
		local rank = if previous and previous.Value == entry.Value then previous.Rank else index
		ranked[index] = { UserId = entry.UserId, Name = entry.Name, Value = entry.Value, Rank = rank }
	end
	return ranked
end

-- A player's rank on the board, or nil when they are not on it.
function Ranking.Find(ranked: { Ranked }, userId: number): number?
	for _, row in ranked do
		if row.UserId == userId then
			return row.Rank
		end
	end
	return nil
end

return Ranking
