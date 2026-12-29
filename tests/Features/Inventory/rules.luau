--!strict
-- Saved inventory fields and the equip check. Pure rules.
local PlayerData = require("../../lib/player-data")
assert(PlayerData.Validate({ Inventory = { RedHat = true } }))
assert(not PlayerData.Validate({ Inventory = { RedHat = 1 } }))
assert(not PlayerData.Validate({ Inventory = { [1] = true } }))

-- Equipping
local Equipping = require("../../../src/server/Features/Inventory/InventoryService/Equipping")
assert(PlayerData.Validate({ Equipped = "RedHat" }))
assert(not PlayerData.Validate({ Equipped = 5 }))
local owned = { Inventory = { RedHat = true } }
local shop = { RedHat = {}, SpeedBoots = {} }
assert(Equipping.Check(owned, shop, "RedHat") == "Ok")
assert(Equipping.Check(owned, shop, "") == "Ok")
assert(Equipping.Check(owned, shop, "SpeedBoots") == "NotOwned")
assert(Equipping.Check(owned, shop, "Nope") == "UnknownItem")
assert(Equipping.Check(owned, shop, 3) == "UnknownItem")

print("PASS inventory rules")
return true
