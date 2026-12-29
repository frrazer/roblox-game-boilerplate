--!strict
-- Error grouping and throttling. Pure rules.
-- Error grouping
local Errors = require("../../../src/server/Features/Errors/ErrorReportService/Errors")
assert(
	Errors.Key("ServerScriptService.Services.ShopService:42: attempt to index nil with 'Hat'")
		== "ShopService:#: attempt to index nil with 'Hat'"
)
assert(Errors.Key('Players.Bob.PlayerScripts.X:7: bad "value 12"') == 'X:#: bad ""')
local seen = {}
assert(
	Errors.Throttle(seen, "a", 0, 60)
		and not Errors.Throttle(seen, "a", 30, 60)
		and Errors.Throttle(seen, "a", 61, 60)
)

print("PASS errors rules")
return true
