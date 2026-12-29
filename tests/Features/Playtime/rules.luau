--!strict
-- Gifts unlock in order, once each. Pure rules.
-- Playtime gifts unlock in order, once each
local PlaytimeGifts = require("../../../src/shared/Features/Playtime/Rules")
local gifts = { { Minutes = 5, Coins = 25 }, { Minutes = 15, Coins = 50 } }
local index, wait = PlaytimeGifts.Next(60, gifts, {})
assert(index == 1 and wait == 240)
index, wait = PlaytimeGifts.Next(400, gifts, {})
assert(index == 1 and wait == 0)
index, wait = PlaytimeGifts.Next(400, gifts, { [1] = true })
assert(index == 2 and wait == 500)
assert(PlaytimeGifts.Next(5000, gifts, { [1] = true, [2] = true }) == nil)

print("PASS playtime rules")
return true
