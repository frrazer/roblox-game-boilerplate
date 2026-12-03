--!strict

-- The Settings menu on the kit Shell (docs/design-system.md): one Row per setting saved in PlayerData.Settings,
-- each with one thumb-size key named "Change". A volume key steps Off, 25%, 50%, 75%, 100% and wraps; a toggle key
-- flips its 0/1 value. Every change goes to the server through SetSetting (cleaned and rate-limited there) and the
-- row redraws from the replicated value, so what shows is what is saved. assets/ui/Settings.model.json is an empty
-- ScreenGui; SettingsController and SoundController apply the values.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packets = require(ReplicatedStorage.Packets)
local Trove = require(ReplicatedStorage.Packages.Trove)
local UI = require(script.Parent.Parent.Parent.Parent:WaitForChild("UI"))
local Types = require(script.Parent.Parent.Types)

-- Volume levels a tap steps through; a saved value between levels steps to the next one up.
local LEVELS = { 0, 0.25, 0.5, 0.75, 1 }

type Setting = {
	Name: string, -- the Row's instance name (scenarios find it)
	Key: string, -- the key in PlayerData.Settings
	Title: string,
	Text: string,
	Toggle: { Off: string, On: string }?, -- a 0/1 setting and its key words; nil for a volume
}

local SETTINGS: { Setting } = {
	{ Name = "Music", Key = "MusicVolume", Title = "Music", Text = "Tap to change the volume" },
	{ Name = "Effects", Key = "SfxVolume", Title = "Sound effects", Text = "Tap to change the volume" },
	{
		Name = "Graphics",
		Key = "LowGraphics",
		Title = "Graphics",
		Text = "Low: no shadows or effects",
		Toggle = { Off = "High", On = "Low" },
	},
	{
		Name = "Motion",
		Key = "ReduceMotion",
		Title = "Reduce motion",
		Text = "Menus change at once",
		Toggle = { Off = "Off", On = "On" },
	},
}

local function nextLevel(current: number): number
	for _, level in LEVELS do
		if level > current + 1e-6 then
			return level
		end
	end
	return LEVELS[1]
end

local function volumeWord(value: number): string
	return if value <= 0 then "Off" else `{math.round(value * 100)}%`
end

local Settings = {}

function Settings.new(context: Types.Context, gui: ScreenGui): Types.Screen
	local trove = Trove.new()
	local controllers = context.Controllers
	local data = controllers.DataController
	local shell = trove:Add(UI.Shell.new({
		Gui = gui,
		Title = "Settings",
		Icon = "Settings",
		Colour = "Blue",
		OnClose = function()
			context.Close("Settings")
		end,
	}))

	for order, setting in SETTINGS do
		local function change()
			local current = data:Get({ "Settings", setting.Key })
			if type(current) ~= "number" then
				return
			end
			local nextValue = if setting.Toggle then (if current == 1 then 0 else 1) else nextLevel(current)
			controllers.SoundController:PlaySfx("Click")
			Packets.SetSetting:Fire(setting.Key, nextValue)
		end
		-- The row's key for a saved value; `...` and disabled until the data arrives.
		local function key(value: any): UI.ButtonProps
			if type(value) ~= "number" then
				return {
					Name = "Change",
					Text = "...",
					Variant = "Secondary",
					Enabled = false,
					OnClick = change,
				}
			end
			local toggle = setting.Toggle
			local word = if toggle then (if value == 1 then toggle.On else toggle.Off) else volumeWord(value)
			local variant: UI.Variant = if toggle
				then (if value == 1 then "Primary" else "Secondary")
				elseif value > 0 then "Blue"
				else "Secondary"
			return { Name = "Change", Text = word, Variant = variant, Enabled = true, OnClick = change }
		end
		local row = UI.Row.new({
			Name = setting.Name,
			Title = setting.Title,
			Text = setting.Text,
			LayoutOrder = order,
			Action = key(nil),
		})
		shell:Add(row)
		trove:Add(data:Observe({ "Settings", setting.Key }, function(value: any)
			row:Update({ Action = key(value) })
		end))
	end

	return {
		Modal = true,
		StartsOpen = false,
		Open = function(_self: Types.Screen)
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

return Settings
