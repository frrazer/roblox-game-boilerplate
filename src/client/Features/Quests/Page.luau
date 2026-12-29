--!strict

-- Daily quests: one row per Features/Quests/Config entry with its progress
-- and reward (a Claim key once it is done); the footer counts down to the daily reset. The server decides progress and claims (QuestService).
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
		Icon = "Trophy",
		-- A reward waits to be claimed.
		Badge = function(): boolean
			for _, entry in view() do
				if entry.Done and not entry.Claimed then
					return true
				end
			end
			return false
		end,
		Rows = function(): { UI.RowProps }
			local rows: { UI.RowProps } = {}
			for _, entry in view() do
				local quest = entry.Quest
				local ready = entry.Done and not entry.Claimed
				table.insert(
					rows,
					{
						Name = `Quest{quest.Id}`,
						Icon = quest.Icon,
						Title = quest.Title,
						Progress = {
							Share = entry.Progress / entry.Goal,
							Text = `{entry.Progress} / {entry.Goal}`,
						},
						Value = if ready then nil elseif entry.Claimed then "Done" else `+{quest.Reward}`,
						ValueIcon = if ready then nil elseif entry.Claimed then "Check" else "Coin",
						Ready = ready,
						Action = if ready
							then {
								Name = "Claim",
								Text = "Claim",
								Icon = "Coin",
								Price = tostring(quest.Reward),
								OnClick = function()
									claim(quest.Id)
								end,
							}
							else nil,
					} :: UI.RowProps
				)
			end
			return rows
		end,
		Status = function(): UI.Status
			return {
				Icon = "Clock",
				Text = "New quests in",
				Note = clock(math.ceil(Rules.SecondsLeft(workspace:GetServerTimeNow()))),
			}
		end,
	}
end
