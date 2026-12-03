--@ scenario quests
--@ fresh
--@ devices all
-- The daily quests window (Screens/Quests.luau on the kit Shell, docs/features/daily-and-quests.md) on every device
-- profile, reached like a player: the daily reward window's Quests key. Every Config/Quests row and the reset
-- countdown hold inside the safe area, the Claim and Close keys are thumb targets clear of the touch controls. The
-- run then completes the "Daily" quest by claiming the daily reward, claims the quest with a tap (the key turns to
-- Done and the coins rise) and checks the server console for the completion and the claim reaching
-- TelemetryService. With saved DataStore data (API access on) a later device run may join with today's quest
-- already claimed; the claim step then says so. Not yet run live.
--@ step Client quests open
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
	task.wait(1.5) -- the daily window opens by itself when a reward is waiting
	if not daily.Enabled then
		H.tap(H.check(gui.Hud:FindFirstChild("DailyButton", true), "Hud DailyButton missing"))
		H.waitFor("daily window open", 10, function()
			return daily.Enabled
		end)
		task.wait(0.3)
	end
	H.tap(H.check(daily:FindFirstChild("QuestsButton", true), "the daily window has no Quests key"))
	local menu = H.waitFor("Quests window open", 10, function()
		local found = gui:FindFirstChild("Quests")
		return found and found:IsA("ScreenGui") and found.Enabled and found
	end)
	H.check(not daily.Enabled, "the daily window stayed open under Quests")
	task.wait(0.5) -- the open pop settles

	H.check(menu.ScreenInsets ~= Enum.ScreenInsets.None, "Quests ignores the safe area")
	local area = { at = menu.AbsolutePosition, size = menu.AbsoluteSize }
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
	local panel = H.check(menu:FindFirstChild("Panel", true), "Quests has no kit Shell panel")
	H.check(within(panel, area), "Quests panel leaves the safe area")
	local panelBox = { at = panel.AbsolutePosition, size = panel.AbsoluteSize }
	local controls = H.touchControls()
	local function thumb(key, label)
		H.reveal(key)
		local size = key.AbsoluteSize
		H.check(size.X >= 44 and size.Y >= 44, `{label} is {size.X} x {size.Y} px, under a thumb target`)
		H.check(within(key, panelBox), `{label} leaves the panel`)
		for _, control in controls do
			H.check(not overlaps(key, control), `{label} under the touch {control.Name}`)
		end
	end
	thumb(H.check(panel:FindFirstChild("Close", true), "Quests has no Close key"), "Close key")
	local reset = H.check(panel:FindFirstChild("Reset", true), "the reset countdown row is missing")
	local countdown = reset:FindFirstChild("Text").Text
	H.check(string.match(countdown, "^%d+:%d%d:%d%d$"), `reset countdown reads "{countdown}"`)
	local rows = {}
	for _, quest in H.config("Quests").Daily do
		local row = H.check(panel:FindFirstChild(`Quest{quest.Id}`, true), `quest row {quest.Id} missing`)
		thumb(
			H.check(row:FindFirstChild("Claim", true), `quest {quest.Id} has no Claim key`),
			`{quest.Id} key`
		)
		rows[quest.Id] = row:FindFirstChild("Text").Text
	end
	panel:FindFirstChild("Body", true).CanvasPosition = Vector2.zero
	task.wait()
	return { device = H.device and H.device.name, countdown = countdown, rows = rows }
end
--@ capture open
--@ step Client claim a quest
do
	local gui = H.player().PlayerGui
	local menu, daily = gui.Quests, gui.DailyReward
	local key = menu:FindFirstChild("QuestDaily", true):FindFirstChild("Claim", true)
	local label = key:FindFirstChild("Label", true)
	if label.Text == "Done" then
		return "the Daily quest was already claimed today (saved data)"
	end
	if not key.Active then
		-- Complete it: claim the daily reward (Quests -> Close, Hud Daily key, Claim).
		H.tap(menu:FindFirstChild("Close", true))
		H.waitFor("Quests closed", 5, function()
			return not menu.Enabled
		end)
		H.tap(gui.Hud:FindFirstChild("DailyButton", true))
		H.waitFor("daily window open", 10, function()
			return daily.Enabled
		end)
		task.wait(0.3)
		H.tap(
			H.check(
				daily:FindFirstChild("Claim", true),
				"no daily reward to claim, so the Daily quest cannot finish"
			)
		)
		H.waitFor("daily window closes after the claim", 10, function()
			return not daily.Enabled
		end)
		H.tap(gui.Hud:FindFirstChild("DailyButton", true))
		H.waitFor("daily window reopened", 10, function()
			return daily.Enabled
		end)
		task.wait(0.3)
		H.tap(daily:FindFirstChild("QuestsButton", true))
		H.waitFor("Quests reopened", 10, function()
			return menu.Enabled
		end)
		H.waitFor("Daily quest claimable", 10, function()
			return key.Active
		end)
		task.wait(0.3)
	end
	local cash = gui.Hud:FindFirstChild("Cash", true)
	local before = tonumber(cash.Text) or 0
	H.tap(key)
	H.waitFor("Daily quest key turns to Done", 10, function()
		return label.Text == "Done" and not key.Active
	end)
	local after = H.waitFor("coin counter rises", 10, function()
		local value = tonumber(cash.Text)
		return value and value > before and value
	end)
	H.checkRewardToast(menu, "Quest reward")
	return {
		coins = { before, after },
		row = menu:FindFirstChild("QuestDaily", true):FindFirstChild("Text").Text,
	}
end
--@ capture claimed
--@ step Server quest reported
do
	local log = H.log()
	H.check(string.find(log, "[Analytics] screen Quests", 1, true), "screen Quests not reported")
	local completed = string.find(log, "[Analytics] quest completed Daily", 1, true)
	local claimed = string.find(log, "[Analytics] quest claimed Daily", 1, true)
	if claimed then
		H.check(completed, "quest claimed without a completion report")
		H.check(
			string.find(log, "[Analytics] economy Source ", 1, true)
				and string.find(log, "DailyQuest_Daily", 1, true),
			"the quest coins were not logged as an economy source"
		)
	end
	return {
		completed = completed ~= nil,
		claimed = if claimed then "quest claimed Daily" else "no claim this run (already claimed today)",
	}
end
