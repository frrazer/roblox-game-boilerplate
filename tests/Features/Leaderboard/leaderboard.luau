--!strict
-- Leaderboard ranking rules (LeaderboardService/Ranking.luau) headless: order, ties, the top-N cut, invalid
-- values and each player's own rank; then the real service publishing the ranked list and every player's rank.
local H = require("../../lib/harness")
local Ranking = require("../../../src/server/Features/Leaderboard/LeaderboardService/Ranking")

local function entry(userId: number, value: any): any
	return { UserId = userId, Name = `p{userId}`, Value = value }
end

-- Order: highest first; a live value replaces the stored one for the same player (it is fresher).
do
	local top = Ranking.Merge({ entry(1, 50), entry(2, 40) }, { entry(2, 90), entry(3, 10) }, 10)
	assert(#top == 3, "every player once")
	assert(top[1].UserId == 2 and top[1].Value == 90, "the live value wins and leads")
	assert(top[2].UserId == 1 and top[3].UserId == 3, "highest first")
end

-- Ties: equal values are ordered by UserId (every server shows the same order) and share their rank; the next
-- value takes its position (1, 2, 2, 4).
do
	local ranked = Ranking.Rank(Ranking.Merge({ entry(9, 5), entry(4, 7) }, { entry(3, 5), entry(8, 1) }, 10))
	local order, ranks = {}, {}
	for _, row in ranked do
		table.insert(order, row.UserId)
		table.insert(ranks, row.Rank)
	end
	assert(table.concat(order, ",") == "4,3,9,8", `tie order {table.concat(order, ",")}`)
	assert(table.concat(ranks, ",") == "1,2,2,4", `competition ranks {table.concat(ranks, ",")}`)
	assert(ranked[1].Name == "p4" and ranked[1].Value == 7, "rows keep their name and value")
end

-- Top-N: at most `size` rows; a tie across the cut keeps the lower UserId; no rows for a size under 1.
do
	local live = {}
	for userId = 1, 12 do
		table.insert(live, entry(userId, 100 - userId))
	end
	table.insert(live, entry(20, 90))
	local top = Ranking.Merge({}, live, 10)
	assert(#top == 10, "capped at the size")
	assert(top[10].UserId == 10 and top[10].Value == 90, "the tie at the cut keeps the lower UserId")
	assert(#Ranking.Merge({}, live, 0) == 0 and #Ranking.Merge({}, live, -3) == 0, "no rows under size 1")
	assert(#Ranking.Merge({}, {}, 10) == 0, "an empty board stays empty")
end

-- Invalid values never reach the board: NaN, infinities, non-numbers, a missing UserId.
do
	local top = Ranking.Merge(
		{ entry(1, 0 / 0), entry(2, math.huge), entry(3, "12"), { Name = "x", Value = 4 } :: any },
		{ entry(4, -math.huge), entry(5, 3) },
		10
	)
	assert(#top == 1 and top[1].UserId == 5, "only finite numeric values are ranked")
	-- A broken live value does not erase a valid stored one.
	local kept = Ranking.Merge({ entry(6, 30) }, { entry(6, 0 / 0) }, 10)
	assert(#kept == 1 and kept[1].Value == 30, "a NaN live value keeps the stored row")
end

-- Self rank: the player's shared rank, or nil when they are not on the board.
do
	local ranked = Ranking.Rank(Ranking.Merge({}, { entry(1, 10), entry(2, 10), entry(3, 4) }, 10))
	assert(Ranking.Find(ranked, 2) == 1, "a tied player shares the top rank")
	assert(Ranking.Find(ranked, 3) == 3, "after a two-way tie comes rank 3")
	assert(Ranking.Find(ranked, 99) == nil, "a player off the board has no rank")
	assert(Ranking.Find({}, 1) == nil)
end

-- The real service: the published list carries ranks, each player gets their own rank (0 when off the board).
do
	local writes = {}
	local attributes: { [string]: any } = {}
	local engine = {
		ReplicatedStorage = {
			Features = { Leaderboard = { Config = { Stat = "Cash", Size = 2, RefreshSeconds = 60 } } },
			Packages = { Trove = H.trove() },
			SetAttribute = function(_self, key: string, value: any)
				attributes[key] = value
			end,
		},
		HttpService = {
			JSONEncode = function(_self, value: any)
				return value
			end,
		},
		DataStoreService = {
			GetOrderedDataStore = function()
				return {
					SetAsync = function(_store, key, value)
						table.insert(writes, { key, value })
					end,
				}
			end,
		},
		RunService = {
			IsStudio = function()
				return true
			end,
		},
		Players = nil :: any,
	}
	local players = { H.player(1), H.player(2), H.player(3) }
	players[1].Name, players[2].Name, players[3].Name = "Ann", "Bob", "Cid"
	local cash = { [1] = 40, [2] = 90, [3] = 40 }
	engine.Players = {
		GetPlayers = function()
			return players
		end,
	}
	local data = H.dataService({})
	function data.GetData(_self, player)
		return { Cash = cash[player.UserId] }
	end
	local loopStarted = false
	local service = H.load("src/server/Features/Leaderboard/LeaderboardService/init.luau", engine, {
		script = { Ranking = Ranking },
		warn = function() end,
		-- Skip the periodic loop and run each final save immediately.
		task = {
			spawn = function(callback)
				if loopStarted then
					callback()
				end
				loopStarted = true
				return "loop"
			end,
			cancel = function() end,
		},
	})
	service:Init({ DataService = data })
	service:Start()
	data.PlayerLoaded:Fire(players[1])
	local board = attributes.Leaderboard
	assert(type(board) == "table" and #board == 2, "the published board is capped at Size")
	assert(board[1].Name == "Bob" and board[1].Rank == 1, "the leader is published with rank 1")
	assert(board[2].Name == "Ann" and board[2].Rank == 2, "the tie at the cut keeps the lower UserId")
	assert(players[2]:GetAttribute("LeaderboardRank") == 1, "the leader sees rank 1")
	assert(players[1]:GetAttribute("LeaderboardRank") == 2)
	assert(players[3]:GetAttribute("LeaderboardRank") == 0, "a player off the board sees 0")
	local leaving = table.remove(players)
	data.PlayerReleasing:Fire(leaving)
	assert(#writes == 1 and writes[1][1] == "3" and writes[1][2] == 40, "save on leave")
	cash[1] = 50
	service:Destroy()
	assert(#writes == 1, "Destroy alone writes nothing: DataService releases the players afterwards")
	H.shutdown(data, {}, players)
	assert(#writes == 3 and writes[2][2] == 50 and writes[3][2] == 90, "the shutdown release saves the rest")
end

print(
	"PASS leaderboard: order, ties share a rank, top-N cut, invalid values dropped, self rank, published ranks, save on leave and shutdown release"
)
return true
