--!strict
-- Saved tutorial fields. Pure rules.
local PlayerData = require("../../lib/player-data")
assert(PlayerData.Validate({ Tutorial = { FirstCoin = true } }))
assert(not PlayerData.Validate({ Tutorial = 2 }))
assert(not PlayerData.Validate({ Tutorial = { FirstCoin = 1 } }))

print("PASS tutorial rules")
return true
