--!strict

-- The global top list as a kit menu (UI.Shell, docs/design-system.md): the player's own rank first, then one row
-- per ranked player. LeaderboardService publishes the ranked list (ReplicatedStorage attribute "Leaderboard",
-- JSON { UserId, Name, Value, Rank }) and each player's rank ("LeaderboardRank", 0 when off the board); the rules
-- live in LeaderboardService/Ranking.luau, this screen only shows them. Opened from the world board's prompt
-- (Components/Leaderboard.luau). assets/ui/Leaderboard.model.json is an empty ScreenGui.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Config.GameConfig)
local Trove = require(ReplicatedStorage.Packages.Trove)
local abbreviate = require(ReplicatedStorage.Utils.Abbreviate)
local UI = require(script.Parent.Parent.Parent.Parent:WaitForChild("UI"))
local Types = require(script.Parent.Parent.Types)

type Row = { UserId: number, Name: string, Value: number, Rank: number }

local MEDALS = 3 -- ranks shown with a star

local Leaderboard = {}

local function decode(raw: any): { Row }
	local ok, entries =
		pcall(HttpService.JSONDecode, HttpService, if type(raw) == "string" then raw else "[]")
	local rows: { Row } = {}
	if not ok or type(entries) ~= "table" then
		return rows
	end
	for _, entry in entries do
		if type(entry) == "table" and type(entry.Value) == "number" and type(entry.Rank) == "number" then
			table.insert(rows, {
				UserId = tonumber(entry.UserId) or 0,
				Name = tostring(entry.Name),
				Value = entry.Value,
				Rank = entry.Rank,
			})
		end
	end
	return rows
end

function Leaderboard.new(context: Types.Context, gui: ScreenGui): Types.Screen
	local trove = Trove.new()
	local player = Players.LocalPlayer
	local stat = GameConfig.Leaderboard.Stat
	local shell = trove:Add(UI.Shell.new({
		Gui = gui,
		Title = "Top players",
		Icon = "Star",
		Colour = "Gold",
		OnClose = function()
			context.Close("Leaderboard")
		end,
	}))
	local own: number? = nil

	local function render()
		shell:Clear()
		local rank = player:GetAttribute("LeaderboardRank")
		local ranked = type(rank) == "number" and rank > 0
		shell:Add(UI.Row.new({
			Name = "SelfRow",
			Icon = "Coin",
			Title = if ranked then `You are #{rank}` else `Not in the top {GameConfig.Leaderboard.Size} yet`,
			Text = if own then abbreviate(own) else "...",
			LayoutOrder = 0,
		}))
		local rows = decode(ReplicatedStorage:GetAttribute("Leaderboard"))
		for index, row in rows do
			local you = row.UserId == player.UserId
			shell:Add(UI.Row.new({
				Name = `Rank{index}`,
				Icon = if row.Rank <= MEDALS then "Star" else nil,
				Title = `#{row.Rank}  {row.Name}{if you then " (you)" else ""}`,
				Text = abbreviate(row.Value),
				LayoutOrder = index,
			}))
		end
		if #rows == 0 then
			shell:Add(UI.Row.new({ Name = "EmptyRow", Title = "No players yet", LayoutOrder = 1 }))
		end
	end

	trove:Connect(ReplicatedStorage:GetAttributeChangedSignal("Leaderboard"), render)
	trove:Connect(player:GetAttributeChangedSignal("LeaderboardRank"), render)
	trove:Add(context.Controllers.DataController:Observe({ stat }, function(value: any)
		own = if type(value) == "number" then value else nil
		render()
	end))
	render()

	return {
		Modal = true,
		StartsOpen = false,
		Open = function(_self: Types.Screen)
			render()
			shell:Open()
		end,
		Close = function(_self: Types.Screen)
			shell:Close()
		end,
		Destroy = function(_self: Types.Screen)
			trove:Destroy()
		end,
	}
end

return Leaderboard
