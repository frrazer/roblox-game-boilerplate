--!strict

-- The contracts between UIController, the menus and what features plug into them (docs/architecture.md, Menus).
local UI = require(script.Parent.Parent.Parent.UI)

-- What a page or a screen gets to work with.
export type Context = {
	Controllers: { [string]: any },
	Data: (path: { string | number }) -> any, -- the player's saved data now; nil until it is loaded
	Notify: (text: string) -> (),
	Open: (menu: string, tab: string?) -> (),
	Close: (menu: string) -> (),
	Click: () -> (), -- the tap sound
	-- Sends one request to the server, one at a time for the whole UI. `reply` turns the answer (ok, value) into the
	-- text to show and the sound to play, each optional; a refusal sounds like an error by default.
	Request: (fire: () -> (boolean?, any), reply: Reply?) -> (),
	Menus: () -> { Menu }, -- the menus this game has, in Config/Menus order
}
export type Reply = (ok: boolean, value: any) -> (string?, string?)

-- One feature's part of a menu (src/client/Features/<Name>/Page.luau returns `function(ctx): Page`). It holds no
-- instance and connects nothing: UIController calls Render again whenever something may have changed.
export type Page = {
	Name: string,
	Menu: string, -- a Config/Menus Name
	Tab: string?, -- pages of one menu with the same Tab share a tab; a menu shows tabs from two up
	Order: number?, -- among the menu's pages
	Render: () -> { UI.RowProps },
	Badge: (() -> string?)?, -- news to flag on the HUD key and the tab
	AutoOpen: (() -> boolean)?, -- asked once, when the player's data arrives: open the menu on this page
	Opened: (() -> ())?, -- the player opened the menu on this page's tab
}

export type Menu = {
	Name: string,
	Icon: string,
	Key: { Text: string, Variant: string }?,
	Badge: () -> string?,
	AutoOpen: () -> string?, -- the tab to open now, when a page asks for it
	Open: (tab: string?) -> (),
	Close: () -> (),
	Refresh: () -> (), -- redraws when open
	Destroy: () -> (),
}

-- An always-visible layer that is not a menu: the core's Screens/*, or a feature's Screen.luau, each returning
-- `function(ctx): Screen`.
export type Screen = {
	Refresh: (() -> ())?,
	Destroy: () -> (),
}

return {}
