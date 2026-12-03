--!strict

-- The main menu, always on screen, built only from kit components (docs/design-system.md): the coin counter
-- top-centre and the key Dock on the right (playtime gift first, then the keys that open the modal screens).
-- assets/ui/Hud.model.json is an empty ScreenGui; the kit draws everything inside the safe area.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Config.GameConfig)
local Packets = require(ReplicatedStorage.Packets)
local PlaytimeGifts = require(ReplicatedStorage.Utils.PlaytimeGifts)
local Trove = require(ReplicatedStorage.Packages.Trove)
local UI = require(script.Parent.Parent.Parent.Parent:WaitForChild("UI"))
local Types = require(script.Parent.Parent.Types)

-- Dock order, top first: key name (tutorial arrows point at it), its word, icon, colour and the modal it toggles.
local KEYS: { { Name: string, Text: string, Icon: string, Variant: UI.Variant, Screen: string } } = {
	{ Name = "ShopButton", Text = "Shop", Icon = "Shop", Variant = "Gold", Screen = "Shop" },
	{
		Name = "InventoryButton",
		Text = "Items",
		Icon = "Inventory",
		Variant = "Orange",
		Screen = "Inventory",
	},
	{ Name = "DailyButton", Text = "Daily", Icon = "Calendar", Variant = "Pink", Screen = "DailyReward" },
	{ Name = "RewardsButton", Text = "Codes", Icon = "Code", Variant = "Blue", Screen = "Rewards" },
	{
		Name = "SettingsButton",
		Text = "Settings",
		Icon = "Settings",
		Variant = "Secondary",
		Screen = "Settings",
	},
}

local Hud = {}

function Hud.new(context: Types.Context, gui: ScreenGui): Types.Screen
	local trove = Trove.new()
	local controllers = context.Controllers
	local root = trove:Add(UI.Mount(gui, UI.Theme.Layer.Hud))

	local cash = UI.Display.new({ Name = "Cash", Icon = "Coin", Text = "..." })
	local dock = trove:Add(UI.Dock.new({ Root = root, Top = cash }))

	-- Playtime gift: counts down from the server-set SessionStart, turns gold when ready.
	local player = Players.LocalPlayer
	local busy = false
	local gift: UI.Button
	local function refresh()
		local started = player:GetAttribute("SessionStart")
		local count = player:GetAttribute("GiftsClaimed")
		if type(started) ~= "number" or type(count) ~= "number" then
			gift.Instance.Visible = false
			return
		end
		local claimed = {}
		for index = 1, count do
			claimed[index] = true
		end
		local index, wait =
			PlaytimeGifts.Next(workspace:GetServerTimeNow() - started, GameConfig.PlaytimeGifts, claimed)
		gift.Instance.Visible = index ~= nil
		local seconds = math.ceil(wait or 0)
		gift:Update({
			Variant = if wait == 0 then "Gold" else "Primary",
			Text = if wait == 0 then "Claim!" else string.format("%d:%02d", seconds // 60, seconds % 60),
		})
	end
	gift = UI.Button.new({
		Name = "GiftButton",
		Size = "Key",
		Icon = "Gift",
		Text = "...",
		Variant = "Primary",
		OnClick = function()
			if busy then
				return
			end
			busy = true
			controllers.SoundController:PlaySfx("Click")
			task.spawn(function()
				local ok = Packets.ClaimPlaytimeGift:Fire()
				busy = false
				if ok == true then
					controllers.SoundController:PlaySfx("Reward")
				end
				refresh()
			end)
		end,
	})
	dock:Add(gift)
	local loop = task.spawn(function()
		while true do
			refresh()
			task.wait(1)
		end
	end)
	trove:Add(function()
		task.cancel(loop)
	end)

	-- The Shop key shows a SALE badge until the shop is opened once.
	local shop: UI.Button? = nil
	for _, key in KEYS do
		local button = UI.Button.new({
			Name = key.Name,
			Size = "Key",
			Icon = key.Icon,
			Text = key.Text,
			Variant = key.Variant,
			Badge = if key.Screen == "Shop" then "SALE" else nil,
			OnClick = function()
				controllers.SoundController:PlaySfx("Click")
				if key.Screen == "Shop" and shop then
					shop:Update({ Badge = "" })
				end
				if controllers.UIController:IsOpen(key.Screen) then
					context.Close(key.Screen)
				else
					context.Open(key.Screen)
				end
			end,
		})
		if key.Screen == "Shop" then
			shop = button
		end
		dock:Add(button)
	end

	local previous: number? = nil
	trove:Add(controllers.DataController:Observe({ "Cash" }, function(value: any)
		if type(value) ~= "number" then
			cash:SetText("...")
			return
		end
		cash:SetText(tostring(value))
		if previous and value > previous then
			controllers.SoundController:PlaySfx("Coin")
			cash:Bump()
		end
		previous = value
	end))

	return {
		Modal = false,
		StartsOpen = true,
		Open = function(_self: Types.Screen)
			gui.Enabled = true
		end,
		Close = function(_self: Types.Screen)
			gui.Enabled = false
		end,
		Destroy = function(_self: Types.Screen)
			trove:Destroy()
		end,
	}
end

return Hud
