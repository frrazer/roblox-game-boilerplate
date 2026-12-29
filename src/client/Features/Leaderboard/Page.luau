--!strict

-- The global top list: the player's own rank first ("LeaderboardRank" attribute, 0 when off the board), then one row per
-- ranked player as LeaderboardService publishes them. Opened from the world board's prompt (Components/Board.luau).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Features.Leaderboard.Config)
local Published = require(ReplicatedStorage.Features.Leaderboard.Published)
local abbreviate = require(ReplicatedStorage.Utils.Abbreviate)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Parent.Controllers.UIController.Types)

local MEDALS = { "Gold", "Silver", "Bronze" }

return function(context: Types.Context): Types.Page
	local player = Players.LocalPlayer
	return {
		Name = "Leaderboard",
		Menu = "Leaderboard",
		Dense = true,
		Status = function(): UI.Status
			return { Icon = "Trophy", Text = `Top {Config.Size}`, Note = "Earn coins to climb" }
		end,
		Rows = function(): { UI.RowProps }
			local rank = player:GetAttribute("LeaderboardRank")
			local own = context.Data({ Config.Stat })
			local rows: { UI.RowProps } = {
				{
					Name = "SelfRow",
					Icon = "Trophy",
					Title = if type(rank) == "number" and rank > 0
						then `You are #{rank}`
						else `Not in the top {Config.Size} yet`,
					Value = if type(own) == "number" then abbreviate(own) else "...",
					ValueIcon = "Coin",
				},
			}
			for index, row in Published.Read() do
				table.insert(
					rows,
					{
						Name = `Rank{index}`,
						Icon = MEDALS[row.Rank],
						Title = `#{row.Rank}  {row.Name}{if row.UserId == player.UserId then " (you)" else ""}`,
						Value = abbreviate(row.Value),
						ValueIcon = "Coin",
					} :: UI.RowProps
				)
			end
			if #rows == 1 then
				table.insert(rows, { Name = "EmptyRow", Title = "No players yet" })
			end
			return rows
		end,
	}
end
