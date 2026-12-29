--!strict

-- One row per setting saved in PlayerData.Settings, each with one thumb-size key named "Change". A volume key steps Off, 25%, 50%, 75%, 100% and wraps; a toggle key
-- flips its 0/1 value. Every change goes to the server through SetSetting (cleaned and rate-limited there) and the
-- row redraws from the replicated value, so what shows is what is saved. SettingsController and
-- SoundController apply the values.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packets = require(ReplicatedStorage.Features.Settings.Packets)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Parent.Controllers.UIController.Types)

-- Volume levels a tap steps through; a saved value between levels steps to the next one up.
local LEVELS = { 0, 0.25, 0.5, 0.75, 1 }

type Setting = {
	Name: string, -- the row's name (scenarios find it)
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

return function(context: Types.Context): Types.Page
	-- The row's key for its saved value; `...` and disabled until the data arrives.
	local function action(setting: Setting): UI.ButtonProps
		local value = context.Data({ "Settings", setting.Key })
		if type(value) ~= "number" then
			return { Name = "Change", Text = "...", Variant = "Secondary", Enabled = false }
		end
		local toggle = setting.Toggle
		return {
			Name = "Change",
			Text = if toggle then (if value == 1 then toggle.On else toggle.Off) else volumeWord(value),
			Variant = if value <= 0 then "Secondary" elseif toggle then "Primary" else "Blue",
			OnClick = function()
				context.Click()
				Packets.SetSetting:Fire(
					setting.Key,
					if toggle then (if value == 1 then 0 else 1) else nextLevel(value)
				)
			end,
		}
	end

	return {
		Name = "Settings",
		Menu = "Settings",
		Render = function(): { UI.RowProps }
			local rows: { UI.RowProps } = {}
			for _, setting in SETTINGS do
				table.insert(
					rows,
					{
						Name = setting.Name,
						Title = setting.Title,
						Text = setting.Text,
						Action = action(setting),
					} :: UI.RowProps
				)
			end
			return rows
		end,
	}
end
