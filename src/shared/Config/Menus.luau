--!strict

-- Every menu of the game, in HUD key order: its look only (docs/design-system.md, Menus). The content comes from the
-- pages features attach to it by Name (src/client/Features/<Name>/Page.luau); a menu no page attaches to does not
-- exist and shows no key. Icons are Theme.Icon names, Colour one of Theme.Menu.Colours, Variant a Button variant.
export type Menu = {
	Name: string, -- the ScreenGui; its HUD key is "<Name>Button"
	Title: string,
	Icon: string,
	Colour: string,
	Key: { Text: string, Variant: string }?, -- the HUD key; a menu without one opens from the world
}

local Menus: { Menu } = {
	{
		Name = "Shop",
		Title = "Shop",
		Icon = "Shop",
		Colour = "Gold",
		Key = { Text = "Shop", Variant = "Gold" },
	},
	{
		Name = "Inventory",
		Title = "Inventory",
		Icon = "Inventory",
		Colour = "Orange",
		Key = { Text = "Items", Variant = "Orange" },
	},
	{
		Name = "Rewards",
		Title = "Rewards",
		Icon = "Gift",
		Colour = "Pink",
		Key = { Text = "Rewards", Variant = "Pink" },
	},
	{
		Name = "Settings",
		Title = "Settings",
		Icon = "Settings",
		Colour = "Blue",
		Key = { Text = "Settings", Variant = "Secondary" },
	},
	{ Name = "Leaderboard", Title = "Top players", Icon = "Star", Colour = "Gold" },
}

return Menus
