--!strict

-- The main menu, always on screen, built only from kit components (docs/design-system.md): the coin counter
-- top-centre and the key Dock on the right, one key per menu that has one (Config/Menus), each with the news its pages
-- flag. The DockKeys attribute on the ScreenGui lists the keys in Dock order, for the Studio scenarios.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local UI = require(script.Parent.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Types)

return function(context: Types.Context): Types.Screen
	local trove = Trove.new()
	local controllers = context.Controllers
	local root = trove:Add(UI.Mount("Hud", UI.Theme.Layer.Hud))
	local cash = UI.Display.new({ Name = "Cash", Icon = "Coin", Text = "..." })
	local dock = trove:Add(UI.Dock.new({ Root = root, Top = cash }))

	local function keyProps(menu: Types.Menu): UI.ButtonProps
		local key = assert(menu.Key)
		return {
			Name = `{menu.Name}Button`,
			Size = "Key",
			Icon = menu.Icon,
			Text = key.Text,
			Variant = key.Variant :: UI.Variant,
			Badge = menu.Badge(),
			OnClick = function()
				context.Click()
				if controllers.UIController:IsOpen(menu.Name) then
					context.Close(menu.Name)
				else
					context.Open(menu.Name)
				end
			end,
		}
	end
	local buttons: { [Types.Menu]: UI.Button } = {}
	local names = {}
	for _, menu in context.Menus() do
		if menu.Key then
			local button = UI.Button.new(keyProps(menu))
			buttons[menu] = button
			dock:Add(button)
			table.insert(names, `{menu.Name}Button`)
		end
	end
	root.Gui:SetAttribute("DockKeys", table.concat(names, ","))

	local previous: number? = nil
	return {
		Refresh = function()
			for menu, button in buttons do
				button:Update(keyProps(menu))
			end
			local value = context.Data({ "Cash" })
			if type(value) ~= "number" or value == previous then
				return
			end
			cash:SetText(tostring(value))
			if previous and value > previous then
				controllers.SoundController:PlaySfx("Coin")
				cash:Bump()
			end
			previous = value
		end,
		Destroy = function()
			trove:Destroy()
		end,
	}
end
