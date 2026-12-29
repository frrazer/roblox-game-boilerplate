--!strict

-- Gifts for staying in one session; each claimable once per session after Minutes of play.
return table.freeze({
	table.freeze({ Minutes = 5, Coins = 25 }),
	table.freeze({ Minutes = 15, Coins = 50 }),
	table.freeze({ Minutes = 30, Coins = 100 }),
})
