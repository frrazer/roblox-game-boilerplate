--!strict
-- Headless Lune suite: the core's pure rules here, then every other file of tests/ and tests/Features/<Name>/ (a file
-- whose name starts with an underscore is a fixture). A suite returns true; adding one needs no line here.
local fs = require("@lune/fs")
local PlayerData = require("../src/server/Data/PlayerData")
local RateLimit = require("../src/shared/Utils/RateLimit")
local Commands = require("../src/server/Utils/ChatCommands")
local CoinReward = require("../src/shared/Utils/CoinReward")
local Day = require("../src/shared/Utils/Day")
local Abbreviate = require("../src/shared/Utils/Abbreviate")
local Locale = require("../src/shared/Utils/Locale")

assert(PlayerData.Validate(table.clone(PlayerData.Template)))
assert(PlayerData.Validate({ Cash = 0 }))
for _, cash in { -1, 0.5, math.huge, 0 / 0, "100" } do
	assert(not PlayerData.Validate({ Cash = cash }))
end
assert(not PlayerData.Validate({ SchemaVersion = 999 }))
assert(not PlayerData.Validate({ Receipts = { ["x"] = -1 } }))
assert(PlayerData.Validate({ Receipts = { ["purchase-1"] = 1 } }))

local limiter = RateLimit.new(2, 1000)
assert(limiter:Allow("a"))
assert(limiter:Allow("a"))
assert(not limiter:Allow("a"))
assert(limiter:Allow("b"))
limiter:Remove("a")
assert(limiter:Allow("a"))
assert(not pcall(RateLimit.new, 0, 1))
assert(not pcall(RateLimit.new, 1, 0))

-- Private bookkeeping never reaches the replica; nested tables stay shared with the profile.
local profileData = table.clone(PlayerData.Template)
profileData.Redeemed = {}
local view = PlayerData.PublicView(profileData)
assert(view.Receipts == nil and view.SchemaVersion == nil and view.LastSeenAt == nil)
assert(view.Cash == 0 and view.Redeemed == profileData.Redeemed)

-- Settings data
assert(PlayerData.Validate({ Settings = { MusicVolume = 0, SfxVolume = 1, Removed = 0.3 } }))
assert(not PlayerData.Validate({ Settings = { MusicVolume = 2 } }))
assert(not PlayerData.Validate({ Settings = { MusicVolume = "loud" } }))
assert(PlayerData.CleanSetting("MusicVolume", 0.333) == 0.33)
assert(PlayerData.CleanSetting("MusicVolume", 7) == 1 and PlayerData.CleanSetting("SfxVolume", -1) == 0)
assert(
	PlayerData.CleanSetting("Unknown", 0.5) == nil and PlayerData.CleanSetting("MusicVolume", 0 / 0) == nil
)
assert(PlayerData.CleanSetting(42, 0.5) == nil and PlayerData.CleanSetting("SfxVolume", "1") == nil)

-- Studio debug command parsing
local name, args = Commands.Parse("  /Cash 100  ")
assert(name == "cash" and args[1] == "100" and #args == 1)
assert(Commands.Parse("hello") == nil and Commands.Parse("/") == nil)
assert(Commands.Amount("-5") == -5 and Commands.Amount("1.5") == nil and Commands.Amount("1e12") == nil)
assert(Commands.Amount(nil) == nil and Commands.Amount("abc") == nil)

-- Display toggles are stored as 0 or 1
assert(
	PlayerData.CleanSetting("LowGraphics", 0.37) == 0 and PlayerData.CleanSetting("ReduceMotion", 0.9) == 1
)
assert(PlayerData.CleanSetting("MusicVolume", 0.37) == 0.37 and PlayerData.CleanSetting("Nope", 1) == nil)

-- One-time grants
assert(PlayerData.Validate({ Redeemed = { Code_WELCOME = true } }))
assert(not PlayerData.Validate({ Redeemed = { Code_X = 1 } }))
-- Coin payout with friend and Premium bonus
assert(CoinReward.Bonus(0, false, 0.1) == 0)
assert(math.abs(CoinReward.Bonus(0.3, true, 0.1) - 0.4) < 1e-9)
assert(CoinReward.Bonus(0, true, 0.1) == 0.1)
assert(CoinReward.Amount(1, 1, 0, 0) == 1)
assert(CoinReward.Amount(1, 2, 0, 0.99) == 2)
assert(CoinReward.Amount(1, 1, 0.1, 0.05) == 2)
assert(CoinReward.Amount(1, 1, 0.1, 0.5) == 1)
assert(CoinReward.Amount(10, 1, 0.3, 0.99) == 13)

-- The UTC day
assert(Day.Today(86400 * 7) == 7 and Day.Today(86400 * 8 - 1) == 7)
assert(Day.SecondsLeft(86400 * 7) == 86400 and Day.SecondsLeft(86400 * 8 - 1) == 1)
assert(Day.Clock(5 * 3600 + 9 * 60 + 7) == "05:09:07")

-- Formatting
assert(
	Abbreviate(999) == "999"
		and Abbreviate(1000) == "1K"
		and Abbreviate(1550) == "1.5K"
		and Abbreviate(2e6) == "2M"
)
assert(Locale.Fill("Day {1}: {2} coins", { 3, 15 }) == "Day 3: 15 coins")
assert(Locale.Fill("Hi {2}", { "a" }) == "Hi {2}")
assert(Locale.Upper("Équiper: ça, là, cœur ÷ 2 ñ") == "ÉQUIPER: ÇA, LÀ, CŒUR ÷ 2 Ñ")

print("PASS pure rules: player data, rate limiting, debug commands, coin bonus, formatting")

local function suites(directory: string)
	for _, file in fs.readDir(`tests/{directory}`) do
		local name = string.match(file, "^([^_].*)%.luau$")
		if name and `{directory}{name}` ~= "run" then
			assert(
				(require :: any)(`./{directory}{name}`) == true,
				`tests/{directory}{file} did not return true`
			)
		end
	end
end
suites("")
for _, feature in fs.readDir("tests/Features") do
	suites(`Features/{feature}/`)
end
