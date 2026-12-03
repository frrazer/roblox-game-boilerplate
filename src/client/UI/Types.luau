--!strict

-- The kit's public contracts (docs/design-system.md). Screens use these through the UI facade.

-- Everything a screen lays out against (Layout.Fit), recomputed whenever the screen or its insets change.
export type Fit = {
	S: number, -- the kit scale: design px -> rendered px
	Area: Vector2, -- the safe area (no notch, no top bar) in design px
	Phone: boolean,
	Touch: boolean,
	Jump: Vector2, -- the touch Jump button's zone from the area's bottom-right corner, design px (zero without touch)
}

-- A plate's colours (Theme.Plates).
export type Plate = {
	Top: Color3?,
	Face: Color3,
	Lip: Color3,
	Line: Color3,
	Text: Color3,
	Stroke: boolean,
}

export type Variant = "Primary" | "Secondary" | "Danger" | "Gold" | "Blue" | "Orange" | "Pink"
export type ButtonSize = "M" | "L" | "Key" | "Close"
export type TextRole = "Title" | "Body" | "Small" | "Key" | "Badge"

export type ButtonProps = {
	Name: string?, -- the instance name (tutorial arrows and tests find a key by it)
	Text: string?,
	Icon: string?, -- a Theme.Icon name
	Variant: Variant?,
	Size: ButtonSize?,
	Enabled: boolean?,
	Badge: string?, -- a red corner badge (SALE, a count)
	LayoutOrder: number?,
	OnClick: (() -> ())?,
}

export type Button = {
	Instance: ImageButton,
	Update: (self: Button, patch: ButtonProps) -> (),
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
	Top: Display?, -- the top-centre value (the coin counter), kept clear of the keys
}

export type Dock = {
	Add: (self: Dock, handle: Handle) -> (),
	Destroy: (self: Dock) -> (),
}

export type RowProps = {
	Name: string?,
	Icon: string?,
	Title: string,
	Text: string?,
	Action: ButtonProps?,
	LayoutOrder: number?,
}

-- Row:Update merges only the fields given; a field left out keeps its current value.
export type RowPatch = {
	Name: string?,
	Icon: string?,
	Title: string?,
	Text: string?,
	Action: ButtonProps?,
	LayoutOrder: number?,
}

export type Row = {
	Instance: Frame,
	Update: (self: Row, patch: RowPatch) -> (),
	Destroy: (self: Row) -> (),
}

export type ToastsProps = {
	Root: Root, -- the mounted screen (Theme.Layer.Toast) it stacks on
	Max: number?, -- the most toasts shown at once (fewer when the screen fits fewer, Layout.Toasts)
}

export type Toasts = {
	SetMax: (self: Toasts, max: number) -> (),
	Show: (self: Toasts, text: string) -> Handle, -- a new toast at the bottom; Destroy it to remove it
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
	Gui: ScreenGui,
	Title: string,
	Icon: string?,
	Colour: string?, -- one of Theme.Menu.Colours
	OnClose: () -> (),
}

export type Shell = {
	Add: (self: Shell, handle: Handle) -> (),
	Clear: (self: Shell) -> (),
	SetTitle: (self: Shell, text: string) -> (),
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
