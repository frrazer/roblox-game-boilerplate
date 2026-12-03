--!strict

-- Daily quests on the kit menu shell (docs/design-system.md): the time left until the daily reset, then one row
-- per Config/Quests entry with its progress, reward and a Claim key that lights up when the quest is done. The
-- server decides progress and claims (QuestService); this screen shows today's state with Utils/DailyQuests.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DailyQuests = require(ReplicatedStorage.Utils.DailyQuests)
local Packets = require(ReplicatedStorage.Packets)
local Quests = require(ReplicatedStorage.Config.Quests)
local Trove = require(ReplicatedStorage.Packages.Trove)
local UI = require(script.Parent.Parent.Parent.Parent:WaitForChild("UI"))
local Types = require(script.Parent.Parent.Types)

local Screen = {}

local function clock(seconds: number): string
	return string.format("%d:%02d:%02d", seconds // 3600, seconds // 60 % 60, seconds % 60)
end

function Screen.new(context: Types.Context, gui: ScreenGui): Types.Screen
	local trove = Trove.new()
	local controllers = context.Controllers
	local shell = trove:Add(UI.Shell.new({
		Gui = gui,
		Title = "Daily Quests",
		Icon = "Star",
		Colour = "Blue",
		OnClose = function()
			context.Close("Quests")
		end,
	}))
	local busy = false
	local reset =
		UI.Row.new({ Name = "Reset", Icon = "Clock", Title = "New quests in", Text = "...", LayoutOrder = 0 })
	shell:Add(reset)
	local rows: { [string]: UI.Row } = {}

	local function claim(id: string)
		if busy then
			return
		end
		busy = true
		controllers.SoundController:PlaySfx("Click")
		task.spawn(function()
			local ok, coins = Packets.ClaimQuest:Fire(id)
			busy = false
			if ok == true then
				controllers.SoundController:PlaySfx("Reward")
				context.Notify(`Quest reward: +{coins} coins`)
			elseif ok == nil then
				context.Notify("No answer, try again.")
			end
		end)
	end

	for order, quest in Quests.Daily do
		local row = UI.Row.new({
			Name = `Quest{quest.Id}`,
			Icon = quest.Icon,
			Title = quest.Title,
			Text = "...",
			Action = {
				Name = "Claim",
				Text = "Claim",
				Icon = "Coin",
				Variant = "Primary",
				Enabled = false,
				OnClick = function()
					claim(quest.Id)
				end,
			},
			LayoutOrder = order,
		})
		rows[quest.Id] = row
		shell:Add(row)
	end

	local function render()
		local now = workspace:GetServerTimeNow()
		reset:Update({ Text = clock(math.ceil(DailyQuests.SecondsLeft(now))) })
		local state = controllers.DataController:Get({ "Quests" })
		for _, entry in DailyQuests.View(state, DailyQuests.Today(now), Quests.Daily) do
			local quest = entry.Quest
			rows[quest.Id]:Update({
				Text = `{entry.Progress}/{entry.Goal} - reward {quest.Reward} coins`,
				Action = {
					Name = "Claim",
					Text = if entry.Claimed then "Done" else "Claim",
					Icon = if entry.Claimed then "Check" else "Coin",
					Variant = if entry.Claimed then "Secondary" else "Primary",
					Enabled = entry.Done and not entry.Claimed,
				},
			})
		end
	end

	trove:Add(controllers.DataController:Observe({ "Quests" }, function()
		render()
	end))
	-- The countdown ticks, and a new UTC day resets the rows, while the window is open.
	local ticking: thread? = nil
	trove:Add(function()
		if ticking then
			task.cancel(ticking)
		end
	end)

	return {
		Modal = true,
		StartsOpen = false,
		Open = function(_self: Types.Screen)
			render()
			shell:Open()
			ticking = task.spawn(function()
				while true do
					task.wait(1)
					render()
				end
			end)
		end,
		Close = function(_self: Types.Screen)
			if ticking then
				task.cancel(ticking)
				ticking = nil
			end
			shell:Close()
		end,
		Destroy = function(_self: Types.Screen)
			trove:Destroy()
		end,
	}
end

return Screen
