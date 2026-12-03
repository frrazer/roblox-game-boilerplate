--@ scenario daily
--@ fresh
--@ devices all
-- The daily reward window (Screens/DailyReward.luau on the kit Shell, docs/features/daily-and-quests.md) on every
-- device profile. A fresh join has a reward waiting, so the window opens by itself: the streak calendar (Day1 to
-- Day7) holds inside the safe area, the Claim and Close keys are thumb targets clear of the touch controls. The
-- run then claims with a tap, like a player: the coin counter rises, the window closes, and reopened with the Hud
-- Daily key it shows day 1 claimed and no Claim key. The server console proves the claim reached TelemetryService.
-- With saved DataStore data (API access on) a later device run may join with today's reward already claimed; the
-- claim step then says so instead of claiming. Not yet run live.
--@ step Client daily opens
do
	local player = H.player()
	H.waitFor("ClientReady", 60, function()
		return player:GetAttribute("ClientReady")
	end)
	H.waitFor("loading screen gone", 15, function()
		return player.PlayerGui:FindFirstChild("Loading") == nil
	end)
	if H.device and H.device.touch then
		H.waitFor("touch Jump button shown", 15, H.touchJump)
	end
	local gui = player.PlayerGui
	local daily = H.check(gui:FindFirstChild("DailyReward"), "DailyReward ScreenGui missing")
	local auto = pcall(H.waitFor, "daily window opens by itself", 8, function()
		return daily.Enabled
	end)
	if not auto then
		-- Already claimed today (saved data): open it with the Hud key instead.
		H.tap(H.check(gui.Hud:FindFirstChild("DailyButton", true), "Hud DailyButton missing"))
		H.waitFor("daily window open", 10, function()
			return daily.Enabled
		end)
	end
	task.wait(0.5) -- the open pop settles

	H.check(daily.ScreenInsets ~= Enum.ScreenInsets.None, "DailyReward ignores the safe area")
	local area = { at = daily.AbsolutePosition, size = daily.AbsoluteSize }
	local function within(object, box)
		local at, size = object.AbsolutePosition, object.AbsoluteSize
		return at.X >= box.at.X - 0.5
			and at.Y >= box.at.Y - 0.5
			and at.X + size.X <= box.at.X + box.size.X + 0.5
			and at.Y + size.Y <= box.at.Y + box.size.Y + 0.5
	end
	local function overlaps(a, b)
		local p, s, q, t = a.AbsolutePosition, a.AbsoluteSize, b.AbsolutePosition, b.AbsoluteSize
		return p.X < q.X + t.X and q.X < p.X + s.X and p.Y < q.Y + t.Y and q.Y < p.Y + s.Y
	end
	local panel = H.check(daily:FindFirstChild("Panel", true), "DailyReward has no kit Shell panel")
	H.check(within(panel, area), "DailyReward panel leaves the safe area")
	if H.device and (H.device.profile == "phone" or H.device.profile == "android") then
		-- Phones: every menu panel takes the safe area's full height (Layout.Panel).
		H.check(
			panel.AbsoluteSize.Y >= area.size.Y - 2,
			`DailyReward panel is {panel.AbsoluteSize.Y} of {area.size.Y} px tall on a phone`
		)
	end
	local panelBox = { at = panel.AbsolutePosition, size = panel.AbsoluteSize }
	local controls = H.touchControls()
	local function thumb(key, label)
		local size = key.AbsoluteSize
		H.check(size.X >= 44 and size.Y >= 44, `{label} is {size.X} x {size.Y} px, under a thumb target`)
		H.check(within(key, panelBox), `{label} leaves the panel`)
		for _, control in controls do
			H.check(not overlaps(key, control), `{label} under the touch {control.Name}`)
		end
	end
	local days = #H.config("GameConfig").DailyRewards
	for day = 1, days do
		H.check(panel:FindFirstChild(`Day{day}`, true), `calendar row Day{day} missing`)
	end
	thumb(H.check(panel:FindFirstChild("Close", true), "DailyReward has no Close key"), "Close key")
	local claim = panel:FindFirstChild("Claim", true)
	if claim then
		thumb(claim, "Claim key")
	end
	local quests = H.check(panel:FindFirstChild("QuestsButton", true), "the quests row has no key")
	return {
		device = H.device and H.device.name,
		autoOpened = auto,
		claimable = claim ~= nil,
		days = days,
		quests = quests.Name,
	}
end
--@ capture open
--@ step Client claim
do
	local gui = H.player().PlayerGui
	local daily = gui.DailyReward
	local claim = daily:FindFirstChild("Claim", true)
	if not claim then
		return "already claimed today (saved data): nothing to claim"
	end
	local cash = H.check(gui.Hud:FindFirstChild("Cash", true), "Hud coin counter missing")
	local before = tonumber(cash.Text) or 0
	H.tap(claim)
	H.waitFor("daily window closes after the claim", 10, function()
		return not daily.Enabled
	end)
	local after = H.waitFor("coin counter rises", 10, function()
		local value = tonumber(cash.Text)
		return value and value > before and value
	end)
	task.wait(0.5)
	H.tap(H.check(gui.Hud:FindFirstChild("DailyButton", true), "Hud DailyButton missing"))
	H.waitFor("daily window reopened", 10, function()
		return daily.Enabled
	end)
	local day1 = H.check(daily:FindFirstChild("Day1", true), "calendar row Day1 missing")
	local text = H.check(day1:FindFirstChild("Text"), "Day1 row has no text line")
	H.check(string.find(text.Text, "claimed", 1, true), `Day1 reads "{text.Text}", not claimed`)
	H.check(daily:FindFirstChild("Claim", true) == nil, "a Claim key is still shown after the claim")
	H.checkRewardToast(daily, `reward: +{after - before} coins`)
	return { coins = { before, after }, day1 = text.Text }
end
--@ capture claimed
--@ step Server claim reported
do
	local log = H.log()
	H.check(string.find(log, "[Analytics] screen DailyReward", 1, true), "screen DailyReward not reported")
	local claimed = string.match(log, "%[Analytics%] daily claimed %d+")
	local economy = string.match(log, "%[Analytics%] economy Source %d+ TimedReward DailyDay%d+[^\n]*")
	if claimed then
		H.check(economy, "the daily coins were not logged as an economy source")
	end
	return { claimed = claimed or "no claim this run (already claimed today)", economy = economy }
end
