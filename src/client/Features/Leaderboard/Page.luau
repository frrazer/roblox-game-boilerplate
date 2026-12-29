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

local MEDALS = 3 -- ranks shown with a star

return function(context: Types.Context): Types.Page
	local player = Players.LocalPlayer
	return {
		Name = "Leaderboard",
		Menu = "Leaderboard",
		Render = function(): { UI.RowProps }
			local rank = player:GetAttribute("LeaderboardRank")
			local own = context.Data({ Config.Stat })
			local rows: { UI.RowProps } = {
				{
					Name = "SelfRow",
					Icon = "Coin",
					Title = if type(rank) == "number" and rank > 0
						then `You are #{rank}`
						else `Not in the top {Config.Size} yet`,
					Text = if type(own) == "number" then abbreviate(own) else "...",
				},
			}
			for index, row in Published.Read() do
				table.insert(
					rows,
					{
						Name = `Rank{index}`,
						Icon = if row.Rank <= MEDALS then "Star" else nil,
						Title = `#{row.Rank}  {row.Name}{if row.UserId == player.UserId then " (you)" else ""}`,
						Text = abbreviate(row.Value),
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
