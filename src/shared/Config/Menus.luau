--!strict

-- Every menu of the game, in HUD key order (docs/design-system.md, Menus). The content comes from the pages features
-- attach to it by Name (src/client/Features/<Name>/Page.luau); a menu no page attaches to does not exist and shows no
-- key. Icons are Theme.Icon names.
export type Menu = {
	Name: string, -- the ScreenGui; its HUD key is "<Name>Button"
	Title: string,
	Icon: string,
	Key: string?, -- the word on its HUD key; a menu without one opens from the world
	Wallet: boolean?, -- shows the player's coins in its header
}

local Menus: { Menu } = {
	{ Name = "Shop", Title = "Shop", Icon = "Shop", Key = "Shop", Wallet = true },
	{ Name = "Inventory", Title = "Items", Icon = "Inventory", Key = "Items", Wallet = true },
	{ Name = "Rewards", Title = "Rewards", Icon = "Gift", Key = "Rewards", Wallet = true },
	{ Name = "Settings", Title = "Settings", Icon = "Settings", Key = "Settings" },
	{ Name = "Leaderboard", Title = "Top players", Icon = "Trophy" },
}

return Menus
