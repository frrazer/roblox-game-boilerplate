--!strict

-- The daily login reward: the streak calendar, one card per day of Features/Daily/Config, today's put forward. Opens by
-- itself once per session when a reward is waiting. The server decides the claim; this only previews it with the
-- shared rules.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Features.Daily.Config)
local Packets = require(ReplicatedStorage.Features.Daily.Packets)
local Rules = require(ReplicatedStorage.Features.Daily.Rules)
local Locale = require(ReplicatedStorage.Utils.Locale)
local Day = require(ReplicatedStorage.Utils.Day)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Parent.Controllers.UIController.Types)

return function(context: Types.Context): Types.Page
	local function evaluate(): (Rules.State?, boolean, number, number)
		local state = context.Data({ "Daily" })
		if type(state) ~= "table" then
			return nil, false, 0, 0
		end
		return state, Rules.Evaluate(state, Day.Today(workspace:GetServerTimeNow()), Config.Rewards)
	end
	local function claimable(): boolean
		local _, ready = evaluate()
		return ready
	end
	local function claim()
		local _, _, streak = evaluate()
		context.Request(function()
			return Packets.ClaimDaily:Fire()
		end, function(ok: boolean, coins: any)
			if ok then
				return `Day {streak} reward: +{coins} coins`, "Reward"
			end
			return nil, nil
		end)
	end

	return {
		Name = "Daily",
		Menu = "Rewards",
		Tab = "Daily",
		Icon = "Calendar",
		Order = 1,
		AutoOpen = claimable,
		Badge = claimable,
		Size = "Whole",
		Cards = function(): { UI.CardProps }
			local state, ready, streak, reward = evaluate()
			if not state then
				return {}
			end
			-- Position in the cycle: days before it are claimed; it is today's day when ready.
			local current = (streak - 1) % #Config.Rewards + 1
			local forward = if ready then current else current % #Config.Rewards + 1
			local cards: { UI.CardProps } = {}
			for day, amount in Config.Rewards do
				local claimed = streak > 0 and (day < current or (day == current and not ready))
				local label = Locale.Format(nil, "DayLabel", { day }, "Day {1}")
				local today = ready and day == current
				table.insert(cards, {
					Name = `Day{day}`,
					-- The art grows with the reward: a coin, then a handful, then a pile, then the chest.
					Icon = if day == #Config.Rewards
						then "Chest"
						elseif day * 3 > #Config.Rewards * 2 then "Coins"
						elseif day * 3 > #Config.Rewards then "CoinsSmall"
						elseif day == 1 then "Coin"
						else "CoinsPair",
					Title = if today then nil else label,
					Ribbon = if today then "Today" elseif day == #Config.Rewards then "Big prize" else nil,
					Mark = if claimed or today then nil else "Lock",
					Text = `+{amount}`,
					Tone = if day == #Config.Rewards then "Legendary" elseif today then "Common" else "Rare",
					Hero = day == #Config.Rewards,
					Done = claimed,
					Selected = day == forward,
					About = if today
						then Locale.Format(nil, "DailyPreview", { streak, reward }, "Day {1}: {2} coins")
						else Locale.Format(nil, "DailyPreview", { day, amount }, "Day {1}: {2} coins"),
					Note = if claimed
						then "Claimed"
						elseif today then "Claim today's reward!"
						elseif day == forward then "Come back tomorrow"
						else nil,
					Action = if today then { Name = "Claim", Text = "Claim", OnClick = claim } else nil,
				})
			end
			return cards
		end,
	}
end
