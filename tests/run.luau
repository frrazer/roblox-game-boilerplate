--!strict
-- Headless Lune suite: the core's pure rules here, then every suite file. Each removable feature's requires and
-- asserts sit in its marked blocks and its suites have one line each (tools/features/features.json).
local PlayerData = require("../src/server/Data/PlayerData")
local RateLimit = require("../src/shared/Utils/RateLimit")
local Commands = require("../src/server/Utils/ChatCommands")
local CoinReward = require("../src/shared/Utils/CoinReward")
local Abbreviate = require("../src/shared/Utils/Abbreviate")
local Locale = require("../src/shared/Utils/Locale")
local DeviceScale = require("../src/client/Controllers/UIController/DeviceScale")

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

-- feature: inventory
assert(PlayerData.Validate({ Inventory = { RedHat = true } }))
assert(not PlayerData.Validate({ Inventory = { RedHat = 1 } }))
assert(not PlayerData.Validate({ Inventory = { [1] = true } }))
-- end feature: inventory

-- feature: shop
local Purchasing = require("../src/server/Services/ShopService/Purchasing")
local DailyDeal = require("../src/shared/Utils/DailyDeal")
local catalog = { Hat = { Price = 5 } }
local function full(item)
	return item.Price
end
local function halved(item)
	return item.Price // 2
end
assert(Purchasing.Check({ Cash = 5, Inventory = {} }, catalog, "Hat", full) == "Ok")
assert(Purchasing.Check({ Cash = 4, Inventory = {} }, catalog, "Hat", full) == "NotEnoughCash")
assert(
	Purchasing.Check({ Cash = 2, Inventory = {} }, catalog, "Hat", halved) == "Ok",
	"the deal price is what is checked"
)
assert(Purchasing.Check({ Cash = 9, Inventory = { Hat = true } }, catalog, "Hat", full) == "AlreadyOwned")
assert(Purchasing.Check({ Cash = 9, Inventory = {} }, catalog, "Nope", full) == "UnknownItem")
assert(Purchasing.Check({ Cash = 9, Inventory = {} }, catalog, 42, full) == "UnknownItem")
assert(Purchasing.Check({ Cash = 9, Inventory = {} }, catalog, "__index", full) == "UnknownItem")

-- Daily deal: one item per day, rotating in Order, discounted, never free
local dealItems = { { Id = "B", Order = 2, Price = 10 }, { Id = "A", Order = 1, Price = 3 } }
assert(
	DailyDeal.ItemId(0, dealItems) == "A"
		and DailyDeal.ItemId(1, dealItems) == "B"
		and DailyDeal.ItemId(2, dealItems) == "A"
)
assert(DailyDeal.ItemId(5, {}) == nil)
assert(
	DailyDeal.Price(dealItems[1], 1, dealItems, 0.3) == 7
		and DailyDeal.Price(dealItems[1], 0, dealItems, 0.3) == 10
)
assert(DailyDeal.Price({ Id = "A", Price = 1 }, 0, dealItems, 0.9) == 1)
assert(DailyDeal.SecondsLeft(86400 * 5) == 86400 and DailyDeal.SecondsLeft(86400 * 5 + 86399) == 1)
-- end feature: shop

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

-- feature: daily
local DailyReward = require("../src/shared/Utils/DailyReward")
assert(PlayerData.Validate({ Daily = { LastClaimDay = 20000, Streak = 3 } }))
assert(not PlayerData.Validate({ Daily = { Streak = -1 } }))

-- Daily streak: first claim, same day, consecutive days, a gap, and the cycle wrap
local rewards = { 5, 10, 15 }
local ok, streak, reward = DailyReward.Evaluate({ LastClaimDay = 0, Streak = 0 }, 100, rewards)
assert(ok and streak == 1 and reward == 5)
assert(not DailyReward.Evaluate({ LastClaimDay = 100, Streak = 1 }, 100, rewards))
ok, streak, reward = DailyReward.Evaluate({ LastClaimDay = 99, Streak = 2 }, 100, rewards)
assert(ok and streak == 3 and reward == 15)
ok, streak, reward = DailyReward.Evaluate({ LastClaimDay = 99, Streak = 3 }, 100, rewards)
assert(ok and streak == 4 and reward == 5)
ok, streak = DailyReward.Evaluate({ LastClaimDay = 97, Streak = 6 }, 100, rewards)
assert(ok and streak == 1)
assert(DailyReward.Today(86400 * 3 + 5) == 3)
-- end feature: daily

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
-- feature: tutorial
assert(PlayerData.Validate({ Tutorial = { FirstCoin = true } }))
assert(not PlayerData.Validate({ Tutorial = 2 }))
assert(not PlayerData.Validate({ Tutorial = { FirstCoin = 1 } }))
-- end feature: tutorial

-- feature: rewards
-- Promo codes
local Redeeming = require("../src/server/Services/CodesService/Redeeming")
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
-- end feature: rewards

-- feature: inventory
-- Equipping
local Equipping = require("../src/server/Services/InventoryService/Equipping")
assert(PlayerData.Validate({ Equipped = "RedHat" }))
assert(not PlayerData.Validate({ Equipped = 5 }))
local owned = { Inventory = { RedHat = true } }
local shop = { RedHat = {}, SpeedBoots = {} }
assert(Equipping.Check(owned, shop, "RedHat") == "Ok")
assert(Equipping.Check(owned, shop, "") == "Ok")
assert(Equipping.Check(owned, shop, "SpeedBoots") == "NotOwned")
assert(Equipping.Check(owned, shop, "Nope") == "UnknownItem")
assert(Equipping.Check(owned, shop, 3) == "UnknownItem")
-- end feature: inventory

-- feature: leaderboard
-- Leaderboard merge: live values win, highest first, ties by UserId, capped
local Ranking = require("../src/server/Services/LeaderboardService/Ranking")
local top = Ranking.Merge(
	{ { UserId = 1, Name = "a", Value = 50 }, { UserId = 2, Name = "b", Value = 40 } },
	{ { UserId = 2, Name = "b", Value = 90 }, { UserId = 3, Name = "c", Value = 50 } },
	2
)
assert(#top == 2 and top[1].UserId == 2 and top[1].Value == 90 and top[2].UserId == 1)
-- Leaderboard ties and short lists
local tied = Ranking.Merge(
	{ { UserId = 9, Name = "z", Value = 5 } },
	{ { UserId = 3, Name = "c", Value = 5 } },
	10
)
assert(#tied == 2 and tied[1].UserId == 3 and tied[2].UserId == 9)
-- end feature: leaderboard

-- Coin payout with friend and Premium bonus
local community = { FriendBonus = 0.1, MaxFriends = 3 }
assert(CoinReward.Bonus(CoinReward.FriendBonus(0, community), false, 0.1) == 0)
assert(math.abs(CoinReward.Bonus(CoinReward.FriendBonus(9, community), true, 0.1) - 0.4) < 1e-9)
assert(CoinReward.FriendBonus(-2, community) == 0 and CoinReward.Bonus(0, true, 0.1) == 0.1)
assert(CoinReward.Amount(1, 1, 0, 0) == 1)
assert(CoinReward.Amount(1, 2, 0, 0.99) == 2)
assert(CoinReward.Amount(1, 1, 0.1, 0.05) == 2)
assert(CoinReward.Amount(1, 1, 0.1, 0.5) == 1)
assert(CoinReward.Amount(10, 1, 0.3, 0.99) == 13)

-- feature: playtime
-- Playtime gifts unlock in order, once each
local PlaytimeGifts = require("../src/shared/Utils/PlaytimeGifts")
local gifts = { { Minutes = 5, Coins = 25 }, { Minutes = 15, Coins = 50 } }
local index, wait = PlaytimeGifts.Next(60, gifts, {})
assert(index == 1 and wait == 240)
index, wait = PlaytimeGifts.Next(400, gifts, {})
assert(index == 1 and wait == 0)
index, wait = PlaytimeGifts.Next(400, gifts, { [1] = true })
assert(index == 2 and wait == 500)
assert(PlaytimeGifts.Next(5000, gifts, { [1] = true, [2] = true }) == nil)
-- end feature: playtime

-- feature: moderation
-- Moderation
local Moderation = require("../src/server/Services/AdminService/Moderation")
local admins = { UserIds = { 7 }, GroupId = 10, MinRank = 200 }
assert(Moderation.IsAdmin(7, admins, 1, 0) and Moderation.IsAdmin(1, admins, 1, 0))
assert(Moderation.IsAdmin(9, admins, 1, 200) and not Moderation.IsAdmin(9, admins, 1, 199))
assert(not Moderation.IsAdmin(9, { UserIds = {}, GroupId = 0, MinRank = 0 }, 1, 255))
local roster = {
	{ Name = "Builder", DisplayName = "Bob", UserId = 1 },
	{ Name = "Bobby", DisplayName = "Rob", UserId = 2 },
}
assert(Moderation.FindTarget(roster, "bob") == roster[1])
assert(Moderation.FindTarget(roster, "bui") == roster[1])
assert(Moderation.FindTarget(roster, "zz") == nil and Moderation.FindTarget(roster, nil) == nil)
local pair = { roster[2], { Name = "Bobcat", DisplayName = "C", UserId = 3 } }
assert((Moderation.FindTarget(pair, "bobc") :: any).UserId == 3)
assert(Moderation.FindTarget(pair, "bob") == nil)
assert(
	Moderation.Duration("30m") == 1800
		and Moderation.Duration("2d") == 172800
		and Moderation.Duration("perm") == -1
)
assert(
	Moderation.Duration("0h") == nil and Moderation.Duration("x") == nil and Moderation.Duration(nil) == nil
)
-- end feature: moderation

-- feature: errors
-- Error grouping
local Errors = require("../src/server/Services/ErrorReportService/Errors")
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
-- end feature: errors

-- Formatting and screen fitting
assert(
	Abbreviate(999) == "999"
		and Abbreviate(1000) == "1K"
		and Abbreviate(1550) == "1.5K"
		and Abbreviate(2e6) == "2M"
)
assert(Locale.Fill("Day {1}: {2} coins", { 3, 15 }) == "Day 3: 15 coins")
assert(Locale.Fill("Hi {2}", { "a" }) == "Hi {2}")
assert(DeviceScale.Fit(1920, 1080, nil, nil) == 1.3 and DeviceScale.Fit(480, 270, nil, nil) == 0.5)
assert(math.abs(DeviceScale.Fit(844, 390, 900, 690) - 390 * 0.9 / 690) < 1e-9)
assert(DeviceScale.Fit(10000, 10000, 500, 400) == 1.3)

-- feature: animated
-- Motion: the spring settles on its target without overshoot, whatever the frame rate.
local Motion = require("../src/shared/Utils/Motion")
for _, dt in { 1 / 240, 1 / 60, 1 / 10, 1 } do
	local position, velocity, peak = 0, 0, 0
	for _ = 1, math.ceil(3 / dt) do
		position, velocity = Motion.Spring(position, velocity, 2, 1.5, dt)
		peak = math.max(peak, position)
	end
	assert(math.abs(position - 2) < 1e-3 and peak <= 2 + 1e-9)
end
assert(math.abs(Motion.Wave(0.25, 1, 3, 0) - 3) < 1e-9 and math.abs(Motion.Wave(0, 1, 3, 0)) < 1e-9)
assert(math.abs(Motion.Stride(0.9, 3, 10) - 0.2) < 1e-9)
-- end feature: animated

print(
	"PASS pure rules: player data, rate limiting, debug commands, coin bonus, formatting and each kept feature's rules"
)
assert(require("./purchases"))
assert(require("./shop"))
assert(require("./sessions"))
assert(require("./data-service"))
assert(require("./packet"))
assert(require("./studio-audio"))
assert(require("./lifecycle"))
assert(require("./telemetry"))
assert(require("./daily-reward-service"))
assert(require("./quests"))
assert(require("./quests-service"))
assert(require("./quests-telemetry"))
assert(require("./settings"))
assert(require("./platformer"))
assert(require("./platformer-service"))
assert(require("./platformer-tester"))
assert(require("./platformer-rhythm"))
assert(require("./ui-kit"))
assert(require("./leaderboard"))
assert(require("./notifications"))
assert(require("./pets"))
assert(require("./pets-service"))
assert(require("./tutorial"))
assert(require("./tutorial-guide"))
assert(require("./pets-living"))
