--!strict

-- Daily reward: coins granted per streak day; the cycle restarts after the last entry.
return table.freeze({
	Rewards = table.freeze({ 5, 10, 15, 20, 25, 30, 50 }),
})
