--!strict

-- The settings saved in PlayerData.Settings: a volume has its level and two keys, Less and More; a choice has one key per
-- option, the current one lit. Every change goes to the server through SetSetting (cleaned and rate-limited there) and
-- the row redraws from the replicated value, so what shows is what is saved. SettingsController and SoundController
-- apply the values.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packets = require(ReplicatedStorage.Features.Settings.Packets)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Parent.Controllers.UIController.Types)

local STEP = 0.25 -- of a volume, per tap

type Setting = {
	Name: string, -- the row's name (scenarios find it)
	Key: string, -- the key in PlayerData.Settings
	Icon: string,
	Title: string,
	Options: { string }?, -- a 0/1 setting: the words for 0 and 1; nil for a volume
}

local function page(
	context: Types.Context,
	tab: string,
	icon: string,
	order: number,
	settings: { Setting }
): Types.Page
	local function set(setting: Setting, value: number)
		context.Click()
		Packets.SetSetting:Fire(setting.Key, value)
	end
	local function row(setting: Setting): UI.RowProps
		local value = context.Data({ "Settings", setting.Key })
		local shown: UI.RowProps = { Name = setting.Name, Icon = setting.Icon, Title = setting.Title }
		if type(value) ~= "number" then
			shown.Text = "..." -- until the data arrives
			return shown
		end
		local keys: { UI.ButtonProps } = {}
		if setting.Options then
			for index, word in setting.Options do
				local own = index - 1
				table.insert(
					keys,
					{
						Name = word,
						Text = word,
						Variant = if value == own then "Primary" else "Off",
						OnClick = function()
							set(setting, own)
						end,
					} :: UI.ButtonProps
				)
			end
		else
			shown.Progress = {
				Share = value,
				Text = if value <= 0 then "Off" else `{math.round(value * 100)}%`,
			}
			for _, key in
				{ { Name = "Less", Icon = "Minus", By = -STEP }, { Name = "More", Icon = "Plus", By = STEP } }
			do
				local target = math.clamp(math.round((value + key.By) / STEP) * STEP, 0, 1)
				table.insert(
					keys,
					{
						Name = key.Name,
						Icon = key.Icon,
						Size = "S",
						Variant = "Secondary",
						Enabled = target ~= value,
						OnClick = function()
							set(setting, target)
						end,
					} :: UI.ButtonProps
				)
			end
		end
		shown.Keys = keys
		return shown
	end
	return {
		Name = tab,
		Menu = "Settings",
		Tab = tab,
		Icon = icon,
		Order = order,
		Rows = function(): { UI.RowProps }
			local rows = {}
			for _, setting in settings do
				table.insert(rows, row(setting))
			end
			return rows
		end,
		Status = function(): UI.Status
			return { Icon = "Check", Text = "Saved automatically" }
		end,
	}
end

return function(context: Types.Context): { Types.Page }
	return {
		page(context, "Audio", "Speaker", 1, {
			{ Name = "Music", Key = "MusicVolume", Icon = "Music", Title = "Music" },
			{ Name = "Effects", Key = "SfxVolume", Icon = "Speaker", Title = "Sound effects" },
		}),
		page(context, "Display", "Monitor", 2, {
			{
				Name = "Graphics",
				Key = "LowGraphics",
				Icon = "Monitor",
				Title = "Graphics",
				Options = { "High", "Low" },
			},
			{
				Name = "Motion",
				Key = "ReduceMotion",
				Icon = "Motion",
				Title = "Reduce motion",
				Options = { "Off", "On" },
			},
		}),
	}
end
