--@ scenario quests
--@ fresh
--@ devices all
-- The daily quests (Rewards menu, Quests tab, docs/features/daily-and-quests.md) on every device profile: every
-- Features/Quests/Config row and the reset countdown show. The run completes the "Daily" quest by claiming the daily
-- reward, claims the quest with a tap (the key turns to Done and the coins rise) and checks the server console for the
-- completion and the claim. With saved DataStore data (API access on) a later device run may join with today's quest
-- already claimed; the claim step then says so, as it does in a game without the Daily feature.
--@ step Client quests open
do
	H.ready()
	H.closeMenus()
	local panel = H.checkMenu(H.openMenu("Rewards", "Quests"))
	local countdown = H.check(panel:FindFirstChild("Note", true), "the reset countdown is missing").Text
	H.check(string.match(countdown, "^%d+:%d%d:%d%d$"), `reset countdown reads "{countdown}"`)
	local rows = {}
	for _, quest in H.feature("Quests", "Config").Daily do
		local row = H.check(H.item(panel, `Quest{quest.Id}`), `quest row {quest.Id} missing`)
		rows[quest.Id] = row:FindFirstChild("Progress", true).Label.Text
	end
	return { device = H.device and H.device.name, countdown = countdown, rows = rows }
end
--@ capture open
--@ step Client claim a quest
do
	local gui = H.player().PlayerGui
	local menu = gui.Rewards
	if not H.item(menu, "QuestDaily") then
		return "no Daily quest: the game has no daily reward"
	end
	local function questKey()
		local row = H.item(menu, "QuestDaily")
		local value = row:FindFirstChild("Value", true)
		return row:FindFirstChild("Claim", true), if H.shown(value) then value.Text else nil
	end
	local key, word = questKey()
	if word == "DONE" then
		return "the Daily quest was already claimed today (saved data)"
	end
	if not key then
		-- Complete it: claim the daily reward on its tab.
		H.openTab(menu, "Daily")
		H.tap(
			H.check(menu:FindFirstChild("Claim", true), "no daily reward to claim: the quest cannot finish")
		)
		H.waitFor("daily reward claimed", 10, function()
			return menu:FindFirstChild("Claim", true) == nil
		end)
		H.openTab(menu, "Quests")
		key = H.waitFor("Daily quest claimable", 10, function()
			local ready = questKey()
			return ready
		end)
	end
	local cash = gui.Hud:FindFirstChild("Cash", true)
	local before = tonumber(cash.Text) or 0
	H.tap(key)
	H.waitFor("the Daily quest reads Done", 10, function()
		local done, text = questKey()
		return text == "DONE" and done == nil
	end)
	local after = H.waitFor("coin counter rises", 10, function()
		local value = tonumber(cash.Text)
		return value and value > before and value
	end)
	H.checkRewardToast(menu, "Quest reward")
	return { coins = { before, after } }
end
--@ capture claimed
--@ step Server quest reported
do
	local log = H.log()
	local completed = string.find(log, "[Analytics] QuestCompleted 1 Daily", 1, true)
	local claimed = string.find(log, "[Analytics] QuestClaimed 1 Daily", 1, true)
	if claimed then
		H.check(completed, "quest claimed without a completion report")
		H.check(
			string.find(log, "[Analytics] economy Source ", 1, true)
				and string.find(log, "DailyQuest_Daily", 1, true),
			"the quest coins were not logged as an economy source"
		)
	end
	return { completed = completed ~= nil, claimed = claimed ~= nil }
end
