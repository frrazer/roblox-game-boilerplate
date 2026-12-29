--!strict
-- Promo code normalising and the redeem check. Pure rules.
-- Promo codes
local Redeeming = require("../../../src/server/Features/Codes/CodesService/Redeeming")
assert(Redeeming.Normalize("  welcome ") == "WELCOME")
assert(
	Redeeming.Normalize("bad code") == nil
		and Redeeming.Normalize("") == nil
		and Redeeming.Normalize(5) == nil
)
local codes = { WELCOME = { Coins = 50, Expires = 0 }, OLD = { Coins = 5, Expires = 100 } }
assert(Redeeming.Check({}, codes, "WELCOME", 1000) == "Ok")
assert(Redeeming.Check({}, codes, "NOPE", 1000) == "Invalid")
assert(Redeeming.Check({}, codes, nil, 1000) == "Invalid")
assert(Redeeming.Check({}, codes, "OLD", 100) == "Invalid")
assert(Redeeming.Check({}, codes, "OLD", 99) == "Ok")
assert(Redeeming.Check({ [Redeeming.Key("WELCOME")] = true }, codes, "WELCOME", 1000) == "AlreadyRedeemed")

print("PASS codes rules")
return true
