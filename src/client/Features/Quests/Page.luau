--!strict

-- Daily quests: the time left until the daily reset, then one row per Features/Quests/Config entry with its progress,
-- reward and a Claim key that lights up when it is done. The server decides progress and claims (QuestService).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Features.Quests.Config)
local Packets = require(ReplicatedStorage.Features.Quests.Packets)
local Rules = require(ReplicatedStorage.Features.Quests.Rules)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Parent.Controllers.UIController.Types)

local function clock(seconds: number): string
	return string.format("%d:%02d:%02d", seconds // 3600, seconds // 60 % 60, seconds % 60)
end

return function(context: Types.Context): Types.Page
	local function view()
		return Rules.View(context.Data({ "Quests" }), Rules.Today(workspace:GetServerTimeNow()), Config.Daily)
	end
	local function claim(id: string)
		context.Request(function()
			return Packets.ClaimQuest:Fire(id)
		end, function(ok: boolean, coins: any)
			if ok then
				return `Quest reward: +{coins} coins`, "Reward"
			end
			return nil, nil
		end)
	end

	return {
		Name = "Quests",
		Menu = "Rewards",
		Tab = "Quests",
		Order = 2,
		-- How many rewards wait to be claimed.
		Badge = function(): string?
			local ready = 0
			for _, entry in view() do
				ready += if entry.Done and not entry.Claimed then 1 else 0
			end
			return if ready > 0 then tostring(ready) else nil
		end,
		Render = function(): { UI.RowProps }
			local rows: { UI.RowProps } = {
				{
					Name = "Reset",
					Icon = "Clock",
					Title = "New quests in",
					Text = clock(math.ceil(Rules.SecondsLeft(workspace:GetServerTimeNow()))),
				},
			}
			for _, entry in view() do
				local quest = entry.Quest
				table.insert(
					rows,
					{
						Name = `Quest{quest.Id}`,
						Icon = quest.Icon,
						Title = quest.Title,
						Text = `{entry.Progress}/{entry.Goal} - reward {quest.Reward} coins`,
						Action = {
							Name = "Claim",
							Text = if entry.Claimed then "Done" else "Claim",
							Icon = if entry.Claimed then "Check" else "Coin",
							Variant = if entry.Claimed then "Secondary" else "Primary",
							Enabled = entry.Done and not entry.Claimed,
							OnClick = function()
								claim(quest.Id)
							end,
						},
					} :: UI.RowProps
				)
			end
			return rows
		end,
	}
end
