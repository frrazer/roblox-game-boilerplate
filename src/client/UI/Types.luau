--!strict

-- The kit's public contracts (docs/design-system.md). Screens use these through the UI facade.

-- Everything a screen lays out against (Layout.Fit), recomputed whenever the screen or its insets change.
export type Fit = {
	S: number, -- the kit scale: design px -> rendered px
	Area: Vector2, -- the safe area (no notch, no top bar) in design px
	Phone: boolean,
	Touch: boolean,
	Jump: Vector2, -- the touch Jump button's zone from the area's bottom-right corner, design px (zero without touch)
	Core: number, -- how much of the area's top-left corner Roblox's own buttons take, design px
	Bar: number, -- how tall Roblox's bar over the area is, design px (zero when the area reaches the top edge)
}

-- A painted image (Theme.Art): what stretches of a nine-slice, the image's width when it is a leaning plate, and the share of its height that is edge at the foot.
export type Art = { Image: string, Slice: Rect?, Width: number?, Lip: number }
-- A plate and the colour of the words on it (Theme.Plates).
export type Plate = { Art: Art, Text: Color3 }
-- A drawn plate (Primitives.Plate).
export type Plated = { Surface: ImageLabel, Face: Frame }

-- Primary: the main action. Secondary: a quiet key on a card. Plain and Selected: a tab, a HUD key. Off: an
-- option not chosen. Danger: close.
export type Variant = "Primary" | "Secondary" | "Plain" | "Selected" | "Off" | "Danger"
export type ButtonSize = "S" | "M" | "L" | "Tab" | "Key" | "Close"
export type TextRole = "Title" | "Head" | "Body" | "Key" | "Small"

export type ButtonProps = {
	Name: string?, -- the instance name (tutorial arrows and tests find a key by it)
	Text: string?,
	Icon: string?, -- a Theme.Icon name
	Variant: Variant?,
	Size: ButtonSize?,
	Enabled: boolean?,
	Price: string?, -- after the icon: "Buy (coin) 25"
	Badge: boolean?, -- a red dot: there is news behind it
	LayoutOrder: number?,
	OnClick: ((text: string) -> ())?, -- text: what the player typed in the same Row's Input ("" without one)
}

export type Button = {
	Instance: ImageButton,
	Update: (self: Button, props: ButtonProps) -> (), -- replaces every prop but Size; Name stays when left out
	Destroy: (self: Button) -> (),
}

export type DisplayProps = {
	Name: string, -- the value label's name ("Cash"); the pill is "<Name>Display"
	Icon: string,
	Text: string,
}

export type Display = {
	Instance: Frame,
	SetText: (self: Display, text: string) -> (),
	Bump: (self: Display) -> (),
	Destroy: (self: Display) -> (),
}

-- Anything a layout can hold.
export type Handle = { Instance: any, Destroy: (self: any) -> () } -- Instance: a GuiObject

export type DockProps = {
	Root: Root, -- the mounted screen it lays out on
	Top: Display?, -- the top right value (the coin counter), over the keys
}

export type Dock = {
	Add: (self: Dock, handle: Handle) -> (),
	Destroy: (self: Dock) -> (),
}

-- How small cards may get before they go to another page: Card, Small (a large collection), Whole (a calendar: one page).
export type CardSize = "Card" | "Small" | "Whole"

-- One thing of a collection: its art, its name, a price or a short line. Selecting it shows About, Note and Action in the
-- menu's footer.
export type CardProps = {
	Name: string, -- unique in its tab
	Icon: string?, -- a Theme.Icon name or an image id
	Model: (() -> Model)?, -- a 3D model in place of the icon, built once per card
	Title: string?,
	Price: string?, -- with a coin; else Text
	Was: string?, -- the price before a discount, struck out
	Text: string?,
	Tone: string?, -- a Theme.Tone name: how rare or generous it is (Rare by default)
	Hero: boolean?, -- the big one of its page: the first or the last card
	Tag: string?, -- a red seal: "-30%"
	Ribbon: string?, -- a red flag over its top: "Today"
	Timer: string?, -- the time left, beside the flag
	Mark: string?, -- a small icon in the corner (Equipped, Lock)
	Dim: boolean?, -- not available: dark art
	Done: boolean?, -- over: dark art under a check
	Selected: boolean?, -- put forward until the player selects another
	About: string?, -- the footer's text, the Title by default
	Note: string?,
	Action: ButtonProps?,
	LayoutOrder: number?,
	Height: number?, -- set by the Shell: a tall card has larger words
	Width: number?, -- set by the Shell
	Wrap: boolean?, -- set by the Shell: its name may take two lines
}

export type Card = {
	Instance: ImageButton,
	Update: (self: Card, props: CardProps) -> (),
	Destroy: (self: Card) -> (),
}

export type RowProps = {
	Name: string, -- unique in its tab: a row keeps its instance while its name is still there
	Icon: string?, -- a Theme.Icon name or an image id
	Title: string,
	Text: string?,
	Progress: { Share: number, Text: string }?, -- a bar in place of Text; Share from 0 to 1
	Input: { Placeholder: string }?, -- a text field in place of Title and Text; a key's OnClick receives its text
	Value: string?, -- at the right, after ValueIcon ("+40", "Done")
	ValueIcon: string?,
	Action: ButtonProps?, -- the one key, or
	Keys: { ButtonProps }?, -- several, left to right (a choice, less and more)
	Ready: boolean?, -- something to claim: a gold frame
	LayoutOrder: number?,
	Height: number?, -- set by the Shell
}

export type Row = {
	Instance: Frame,
	Update: (self: Row, props: RowProps) -> (), -- replaces every prop but Name
	Destroy: (self: Row) -> (),
}

export type ToastsProps = {
	Root: Root, -- the mounted screen (Theme.Layer.Toast) it stacks on
	Max: number?, -- the most toasts shown at once (fewer when the screen fits fewer, Layout.Toasts)
}

-- What a notification says (Theme.Notice): news, done, something won, a feat, a refusal.
export type NoticeKind = "Info" | "Good" | "Reward" | "Win" | "Bad"
export type Toast = {
	Instance: Frame,
	Leave: (self: Toast) -> (), -- goes back up (Theme.Motion.Drop seconds); Destroy it then
	Destroy: (self: Toast) -> (),
}

export type Toasts = {
	SetMenu: (self: Toasts, open: boolean) -> (), -- over an open menu: one toast, on its header
	Show: (self: Toasts, text: string, kind: NoticeKind?) -> Toast, -- a new toast at the bottom (Info by default)
	Destroy: (self: Toasts) -> (),
}

export type GuideProps = {
	Root: Root, -- the mounted screen (Theme.Layer.Toast, so the pointer shows over menus) it draws on
}

-- The guide card: a Theme.Icon name, a Body title and a Small hint.
export type GuideCard = {
	Icon: string,
	Title: string,
	Text: string,
}

export type Guide = {
	Instance: Frame,
	Show: (self: Guide, card: GuideCard?) -> (), -- nil hides the card
	-- Points at a GuiObject on any kit screen, clear of `avoid` (other keys) and the touch controls; nil hides it.
	-- Call again whenever the target may have moved; a new target pops the pointer.
	Point: (self: Guide, target: GuiObject?, avoid: { GuiObject }?) -> (),
	Destroy: (self: Guide) -> (),
}

export type ShellProps = {
	Name: string, -- the ScreenGui's name
	Title: string,
	OnClose: () -> (),
}

export type Tab = { Name: string, Icon: string?, Badge: boolean? }

-- What the footer says under rows (cards say it themselves): a line, and a short one under it.
export type Status = { Icon: string?, Text: string, Note: string? }

-- Everything a menu shows: Cards or Rows. Rendering the same content again changes nothing on screen.
export type ShellContent = {
	Cards: { CardProps }?,
	Size: CardSize?,
	Rows: { RowProps }?,
	Dense: boolean?, -- a list of thin rows
	Status: Status?,
	Empty: string?, -- shown when there is nothing
	Wallet: string?, -- the player's coins, in the header
	Tabs: { Tab }?, -- the rail; none with fewer than two
	Tab: string?, -- the selected one
	OnTab: ((name: string) -> ())?,
	OnTap: (() -> ())?, -- a card was selected or a page turned
}

export type Shell = {
	Gui: ScreenGui,
	Render: (self: Shell, content: ShellContent) -> (),
	Open: (self: Shell) -> (),
	Close: (self: Shell) -> (),
	Destroy: (self: Shell) -> (),
}

-- A mounted kit screen: its ScreenGui and the scaled root every component goes in.
export type Root = {
	Gui: ScreenGui,
	Frame: Frame,
	Fit: Fit, -- the latest fit
	OnFit: (self: Root, callback: (fit: Fit) -> ()) -> (), -- called now and on every resize
	Destroy: (self: Root) -> (),
}

return {}
