--!strict

-- Daily login reward on the kit menu shell (docs/design-system.md): a streak row, then the streak calendar (one
-- row per day of GameConfig.DailyRewards: claimed with a check, today with the Claim key, later days locked) and
-- a row that opens the daily quests. Opens by itself once per session when a reward is waiting. The server decides
-- the claim; this screen only previews it with the shared rules (Utils/DailyReward).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DailyReward = require(ReplicatedStorage.Utils.DailyReward)
local GameConfig = require(ReplicatedStorage.Config.GameConfig)
local Locale = require(ReplicatedStorage.Utils.Locale)
local Packets = require(ReplicatedStorage.Packets)
-- feature: quests
local DailyQuests = require(ReplicatedStorage.Utils.DailyQuests)
local Quests = require(ReplicatedStorage.Config.Quests)
-- end feature: quests
local Trove = require(ReplicatedStorage.Packages.Trove)
local UI = require(script.Parent.Parent.Parent.Parent:WaitForChild("UI"))
local Types = require(script.Parent.Parent.Types)

local Screen = {}

function Screen.new(context: Types.Context, gui: ScreenGui): Types.Screen
	local trove = Trove.new()
	local controllers = context.Controllers
	local shell = trove:Add(UI.Shell.new({
		Gui = gui,
		Title = "Daily Reward",
		Icon = "Calendar",
		Colour = "Pink",
		OnClose = function()
			context.Close("DailyReward")
		end,
	}))
	local autoOpened = false
	local busy = false

	local function claim()
		if busy then
			return
		end
		busy = true
		controllers.SoundController:PlaySfx("Click")
		task.spawn(function()
			local ok = Packets.ClaimDaily:Fire()
			busy = false
			if ok == true then
				controllers.SoundController:PlaySfx("Reward")
				context.Close("DailyReward")
			elseif ok == nil then
				context.Notify("No answer, try again.")
			end
		end)
	end

	local function render()
		local state = controllers.DataController:Get({ "Daily" })
		if type(state) ~= "table" then
			return
		end
		local now = workspace:GetServerTimeNow()
		local claimable, streak, reward =
			DailyReward.Evaluate(state, DailyReward.Today(now), GameConfig.DailyRewards)
		local days = #GameConfig.DailyRewards
		-- Position in the cycle: days before it are claimed; it is today's day when claimable.
		local current = (streak - 1) % days + 1
		shell:Clear()
		shell:Add(UI.Row.new({
			Name = "Streak",
			Icon = "Star",
			Title = if claimable
				then Locale.Format(nil, "DailyPreview", { streak, reward }, "Day {1}: {2} coins")
				elseif state.Streak == 1 then "Streak: 1 day"
				else `Streak: {state.Streak} days`,
			Text = if claimable then "Claim today's reward!" else "Come back tomorrow for your next reward.",
			LayoutOrder = 0,
		}))
		for day, amount in GameConfig.DailyRewards do
			local claimed = streak > 0 and (day < current or (day == current and not claimable))
			local today = claimable and day == current
			shell:Add(UI.Row.new({
				Name = `Day{day}`,
				Icon = if claimed then "Check" elseif today then "Gift" else "Lock",
				Title = Locale.Format(nil, "DayLabel", { day }, "Day {1}"),
				Text = `{amount} coins` .. if claimed then " - claimed" else "",
				Action = if today
					then {
						Name = "Claim",
						Text = "Claim",
						Icon = "Coin",
						Variant = "Primary",
						OnClick = claim,
					}
					else nil,
				LayoutOrder = day,
			}))
		end
		-- feature: quests
		local quests = controllers.DataController:Get({ "Quests" })
		local done = 0
		for _, entry in DailyQuests.View(quests, DailyQuests.Today(now), Quests.Daily) do
			done += if entry.Done then 1 else 0
		end
		shell:Add(UI.Row.new({
			Name = "QuestsRow",
			Icon = "Star",
			Title = "Daily quests",
			Text = `{done}/{#Quests.Daily} done today`,
			Action = {
				Name = "QuestsButton",
				Text = "Quests",
				Variant = "Blue",
				OnClick = function()
					controllers.SoundController:PlaySfx("Click")
					context.Open("Quests")
				end,
			},
			LayoutOrder = days + 1,
		}))
		-- end feature: quests
		if claimable and not autoOpened then
			autoOpened = true
			-- Deferred: UIController registers this screen only after new() returns.
			task.defer(context.Open, "DailyReward")
		end
	end

	trove:Add(controllers.DataController:Observe({ "Daily" }, function(state: any)
		if type(state) == "table" then
			render()
		end
	end))
	-- feature: quests
	-- The quests row's count follows quest progress while the window is open.
	trove:Add(controllers.DataController:Observe({ "Quests" }, function()
		if controllers.UIController:IsOpen("DailyReward") then
			render()
		end
	end))
	-- end feature: quests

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

return Screen
