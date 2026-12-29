--@ scenario daily
--@ fresh
--@ devices all
-- The daily reward (Rewards menu, Daily tab, docs/features/daily-and-quests.md) on every device profile. A fresh join
-- has a reward waiting, so the menu opens by itself on the streak calendar. The run claims with a tap, like a player:
-- the coin counter rises, day 1 reads claimed and the Claim key goes. The server console proves the claim reached
-- TelemetryService. With saved DataStore data (API access on) a later device run may join with today's reward already
-- claimed; the claim step then says so instead of claiming. Not yet run live.
--@ step Client daily opens
do
	local gui = H.ready()
	local menu = H.check(gui:FindFirstChild("Rewards"), "Rewards ScreenGui missing")
	local auto = pcall(H.waitFor, "the daily reward opens by itself", 8, function()
		return menu.Enabled
	end)
	if auto then
		task.wait(0.5) -- the open pop settles
	else
		H.openMenu("Rewards", "Daily") -- already claimed today (saved data)
	end
	local panel, keys = H.checkMenu(menu)
	local days = #H.feature("Daily", "Config").Rewards
	for day = 1, days do
		H.check(panel:FindFirstChild(`Day{day}`, true), `calendar row Day{day} missing`)
	end
	return { device = H.device and H.device.name, autoOpened = auto, days = days, keys = keys }
end
--@ capture open
--@ step Client claim
do
	local gui = H.player().PlayerGui
	local menu = gui.Rewards
	local claim = menu:FindFirstChild("Claim", true)
	if not claim then
		return "already claimed today (saved data): nothing to claim"
	end
	local cash = H.check(gui.Hud:FindFirstChild("Cash", true), "Hud coin counter missing")
	local before = tonumber(cash.Text) or 0
	H.tap(claim)
	local after = H.waitFor("coin counter rises", 10, function()
		local value = tonumber(cash.Text)
		return value and value > before and value
	end)
	local text = H.waitFor("Day1 reads claimed", 5, function()
		local line = menu:FindFirstChild("Day1", true):FindFirstChild("Text")
		return string.find(line.Text, "claimed", 1, true) and line.Text
	end)
	H.check(menu:FindFirstChild("Claim", true) == nil, "a Claim key is still shown after the claim")
	H.checkRewardToast(menu, `reward: +{after - before} coins`)
	return { coins = { before, after }, day1 = text }
end
--@ capture claimed
--@ step Server claim reported
do
	local log = H.log()
	H.check(string.find(log, "[Analytics] screen Rewards", 1, true), "screen Rewards not reported")
	local claimed = string.match(log, "%[Analytics%] DailyClaimed %d+")
	local economy = string.match(log, "%[Analytics%] economy Source %d+ TimedReward DailyDay%d+[^\n]*")
	if claimed then
		H.check(economy, "the daily coins were not logged as an economy source")
	end
	return { claimed = claimed or "no claim this run (already claimed today)", economy = economy }
end
