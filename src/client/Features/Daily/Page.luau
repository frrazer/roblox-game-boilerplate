--!strict

-- The daily login reward: a streak row, then the streak calendar (one row per day of Features/Daily/Config). Opens by
-- itself once per session when a reward is waiting. The server decides the claim; this only previews it with the
-- shared rules.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Features.Daily.Config)
local Packets = require(ReplicatedStorage.Features.Daily.Packets)
local Rules = require(ReplicatedStorage.Features.Daily.Rules)
local Locale = require(ReplicatedStorage.Utils.Locale)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Parent.Controllers.UIController.Types)

return function(context: Types.Context): Types.Page
	local function evaluate(): (Rules.State?, boolean, number, number)
		local state = context.Data({ "Daily" })
		if type(state) ~= "table" then
			return nil, false, 0, 0
		end
		return state, Rules.Evaluate(state, Rules.Today(workspace:GetServerTimeNow()), Config.Rewards)
	end
	local function claimable(): boolean
		local _, ready = evaluate()
		return ready
	end
	local function claim()
		context.Request(function()
			return Packets.ClaimDaily:Fire()
		end, function(ok: boolean)
			return nil, if ok then "Reward" else nil
		end)
	end

	return {
		Name = "Daily",
		Menu = "Rewards",
		Tab = "Daily",
		Order = 1,
		AutoOpen = claimable,
		Badge = function(): string?
			return if claimable() then "!" else nil
		end,
		Render = function(): { UI.RowProps }
			local state, ready, streak, reward = evaluate()
			if not state then
				return {}
			end
			-- Position in the cycle: days before it are claimed; it is today's day when ready.
			local current = (streak - 1) % #Config.Rewards + 1
			local rows: { UI.RowProps } = {
				{
					Name = "Streak",
					Icon = "Star",
					Title = if ready
						then Locale.Format(nil, "DailyPreview", { streak, reward }, "Day {1}: {2} coins")
						elseif state.Streak == 1 then "Streak: 1 day"
						else `Streak: {state.Streak} days`,
					Text = if ready
						then "Claim today's reward!"
						else "Come back tomorrow for your next reward.",
					Action = if ready
						then {
							Name = "Claim",
							Text = "Claim",
							Icon = "Coin",
							Variant = "Primary",
							OnClick = claim,
						}
						else nil,
				},
			}
			for day, amount in Config.Rewards do
				local claimed = streak > 0 and (day < current or (day == current and not ready))
				local today = ready and day == current
				table.insert(rows, {
					Name = `Day{day}`,
					Icon = if claimed then "Check" elseif today then "Gift" else "Lock",
					Title = Locale.Format(nil, "DayLabel", { day }, "Day {1}"),
					Text = `{amount} coins` .. if claimed then " - claimed" else "",
				})
			end
			return rows
		end,
	}
end
