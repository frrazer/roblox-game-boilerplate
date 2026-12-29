--!strict

-- The contracts between UIController, the menus and what features plug into them (docs/architecture.md, Menus).
local UI = require(script.Parent.Parent.Parent.UI)

-- What a page or a screen gets to work with.
export type Context = {
	Controllers: { [string]: any },
	Data: (path: { string | number }) -> any, -- the player's saved data now; nil until it is loaded
	Notify: (text: string, kind: UI.NoticeKind?) -> (), -- a notification (Theme.Notice; Info by default)
	Open: (menu: string, tab: string?) -> (),
	Close: (menu: string) -> (),
	Click: () -> (), -- the tap sound
	-- Sends one request to the server, one at a time for the whole UI. `reply` turns the answer (ok, value) into the
	-- text to show and the sound to play, each optional; a refusal sounds like an error by default.
	Request: (fire: () -> (boolean?, any), reply: Reply?) -> (),
	Menus: () -> { Menu }, -- the menus this game has, in Config/Menus order
}
export type Reply = (ok: boolean, value: any) -> (string?, string?)

-- One feature's part of a menu (src/client/Features/<Name>/Page.luau returns `function(ctx)` giving one Page, or a list
-- of them). It holds no instance and connects nothing: UIController calls Cards or Rows again whenever something may
-- have changed.
export type Page = {
	Name: string,
	Menu: string, -- a Config/Menus Name
	Tab: string?, -- pages of one menu with the same Tab share a tab; a menu shows tabs from two up
	Icon: string?, -- the tab's Theme.Icon name
	Order: number?, -- among the menu's pages
	-- What it shows: things to pick from (UI.CardProps), or lines (UI.RowProps).
	Cards: (() -> { UI.CardProps })?,
	Rows: (() -> { UI.RowProps })?,
	Size: UI.CardSize?, -- how small its cards may get
	Dense: boolean?, -- thin rows: a long list
	Empty: string?, -- shown when there is nothing
	Status: (() -> UI.Status)?, -- what the footer says under rows; a tab shows its first page's
	Badge: (() -> boolean)?, -- whether there is news: a red dot on the HUD key and the tab
	AutoOpen: (() -> boolean)?, -- asked once, when the player's data arrives: open the menu on this page
	Opened: (() -> ())?, -- the player opened the menu on this page's tab
}

export type Menu = {
	Name: string,
	Icon: string,
	Key: string?, -- the word on its HUD key
	Badge: () -> boolean,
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
