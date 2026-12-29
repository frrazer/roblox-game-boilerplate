--!strict

-- Gifts for staying in one session: one row per Features/Playtime/Config entry, claimed in order. Counts down from the
-- server-set SessionStart attribute; the server decides the claim (PlaytimeService).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Gifts = require(ReplicatedStorage.Features.Playtime.Config)
local Packets = require(ReplicatedStorage.Features.Playtime.Packets)
local Rules = require(ReplicatedStorage.Features.Playtime.Rules)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Parent.Controllers.UIController.Types)

return function(context: Types.Context): Types.Page
	local player = Players.LocalPlayer
	-- The next gift and the seconds until it is ready; nil once every gift is taken.
	local function nextGift(): (number?, number)
		local started, count = player:GetAttribute("SessionStart"), player:GetAttribute("GiftsClaimed")
		if type(started) ~= "number" or type(count) ~= "number" then
			return 1, Gifts[1].Minutes * 60
		end
		local claimed = {}
		for index = 1, count do
			claimed[index] = true
		end
		return Rules.Next(workspace:GetServerTimeNow() - started, Gifts, claimed)
	end
	local function claim()
		context.Request(function()
			return Packets.ClaimPlaytimeGift:Fire()
		end, function(ok: boolean, coins: any)
			if ok then
				return `Playtime gift: +{coins} coins`, "Reward"
			end
			return nil, nil
		end)
	end

	return {
		Name = "Gifts",
		Menu = "Rewards",
		Tab = "Gifts",
		Order = 3,
		Icon = "Gift",
		Badge = function(): boolean
			local index, wait = nextGift()
			return index ~= nil and wait == 0
		end,
		Rows = function(): { UI.RowProps }
			local rows: { UI.RowProps } = {}
			local current, wait = nextGift()
			local seconds = math.ceil(wait)
			for index, gift in Gifts do
				local taken = current == nil or index < current
				local ready = index == current and wait == 0
				-- Gifts open one after the other: the bar counts the minutes of the next one.
				local share = if taken or ready
					then 1
					elseif index == current then 1 - wait / (gift.Minutes * 60)
					else 0
				table.insert(
					rows,
					{
						Name = `Gift{index}`,
						Icon = if index == #Gifts then "Chest" else "Gift",
						Title = `Play {gift.Minutes} minutes`,
						Progress = {
							Share = share,
							Text = if taken or ready
								then `{gift.Minutes} / {gift.Minutes}`
								elseif index == current then string.format(
									"%d:%02d left",
									seconds // 60,
									seconds % 60
								)
								else "Next",
						},
						Value = if ready then nil elseif taken then "Done" else `+{gift.Coins}`,
						ValueIcon = if ready then nil elseif taken then "Check" else "Coin",
						Ready = ready,
						Action = if ready
							then {
								Name = "Claim",
								Text = "Claim",
								Icon = "Coin",
								Price = tostring(gift.Coins),
								OnClick = claim,
							}
							else nil,
					} :: UI.RowProps
				)
			end
			return rows
		end,
		Status = function(): UI.Status
			return { Icon = "Gift", Text = "Free gifts", Note = "Keep playing to open them" }
		end,
	}
end
