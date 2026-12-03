--!strict

-- Pure kit geometry (tested in tests/ui-kit.luau): the kit scale, the HUD key grid and the menu panel, all clear
-- of the Roblox touch controls. Areas are the safe area (no notch, no top bar) in design px unless named Px.
local Theme = require(script.Parent.Theme)
local Types = require(script.Parent.Types)

local Layout = {}

type Fit = Types.Fit

-- The kit scale for a safe area of `areaPx` rendered px.
function Layout.Scale(areaPx: Vector2): number
	local design, range = Theme.Scale.Design, Theme.Scale.Range
	return math.clamp(math.min(areaPx.X / design.X, areaPx.Y / design.Y), range.X, range.Y)
end

-- The Jump button's zone in rendered px for a screen of `screenPx` (PlayerModule TouchJump's two sizes).
function Layout.JumpPx(screenPx: Vector2, touch: boolean): Vector2
	if not touch then
		return Vector2.zero
	end
	local zones = Theme.Touch.Jump
	return if math.min(screenPx.X, screenPx.Y) <= Theme.Touch.SmallSide then zones.Small else zones.Large
end

function Layout.Fit(areaPx: Vector2, screenPx: Vector2, touch: boolean): Fit
	local s = Layout.Scale(areaPx)
	return {
		S = s,
		Area = areaPx / s,
		Phone = areaPx.Y < Theme.Scale.Phone,
		Touch = touch,
		Jump = Layout.JumpPx(screenPx, touch) / s,
	}
end

-- The thumbstick's input frame in design px (top-left, size), or nil without touch.
function Layout.Thumb(fit: Fit): (Vector2?, Vector2?)
	if not fit.Touch then
		return nil, nil
	end
	local size = Vector2.new(fit.Area.X * Theme.Touch.Thumb.X, fit.Area.Y * Theme.Touch.Thumb.Y)
	return Vector2.new(0, fit.Area.Y - size.Y), size
end

-- The thumbstick's drawn pad in design px (top-left, size), or nil without touch: the resting stick sits in the
-- bottom-left corner as low as the Jump button, so its zone is the input frame's width (Theme.Touch.Thumb) by the
-- Jump zone's height. Phone HUD keys stay above it.
function Layout.Stick(fit: Fit): (Vector2?, Vector2?)
	if not fit.Touch then
		return nil, nil
	end
	local size = Vector2.new(fit.Area.X * Theme.Touch.Thumb.X, fit.Jump.Y)
	return Vector2.new(0, fit.Area.Y - size.Y), size
end

-- A phone's HUD key: Theme.Size.Key shrunk until its word renders at the text floor (never larger than Key).
function Layout.PhoneKey(fit: Fit): Vector2
	local shrink = math.min(1, Theme.Text.Floor / (Theme.Text.Key * fit.S))
	return Vector2.new(math.ceil(Theme.Size.Key.X * shrink), math.ceil(Theme.Size.Key.Y * shrink))
end

-- One edge block of HUD keys: `count` keys of `key` from the top of the band [top, bottom], as many rows as fit,
-- centred in it; extra keys start another column towards the screen centre. `edge` is the x of the outer column.
local function block(count: number, key: Vector2, top: number, bottom: number, edge: number, step: number)
	local gap = Theme.Hud.Gap
	local rows = math.max(1, math.floor((bottom - top + gap) / (key.Y + gap)))
	rows = math.min(rows, math.max(count, 1))
	local columns = math.ceil(count / rows)
	-- Balance the columns (5 keys in 2 columns: 3 + 2, never 4 + 1).
	rows = math.ceil(count / math.max(columns, 1))
	local height = rows * key.Y + (rows - 1) * gap
	local first = top + math.max(0, (bottom - top - height) / 2)
	local positions = {}
	for index = 1, count do
		local column = (index - 1) // rows
		local row = (index - 1) % rows
		positions[index] = Vector2.new(edge + column * step, math.floor(first + row * (key.Y + gap)))
	end
	return positions
end

-- The HUD keys. Tablet and PC: one block of Theme.Size.Key down the right edge above the Jump zone. Phone: keys
-- as small as their word allows (Layout.PhoneKey), the first half in a column hugging the right edge above the Jump button and the
-- rest in a column hugging the left edge above the thumbstick pad (Layout.Stick); a column too short for its
-- keys wraps into a second one beside it, so nothing sits in the middle of the screen. Returns each key's
-- top-left and the key size.
function Layout.Keys(fit: Fit, count: number): ({ Vector2 }, Vector2)
	local gap, margin = Theme.Hud.Gap, Theme.Hud.Margin
	local function above(zone: number): number
		return fit.Area.Y - margin - (if zone > 0 then zone + gap else 0)
	end
	if not fit.Phone then
		local key = Theme.Size.Key
		local right = fit.Area.X - margin - key.X
		return block(count, key, margin, above(fit.Jump.Y), right, -(key.X + gap)), key
	end
	local key = Layout.PhoneKey(fit)
	local rightCount = math.ceil(count / 2)
	local positions =
		block(rightCount, key, margin, above(fit.Jump.Y), fit.Area.X - margin - key.X, -(key.X + gap))
	for _, at in block(count - rightCount, key, margin, above(fit.Jump.Y), margin, key.X + gap) do
		table.insert(positions, at)
	end
	return positions, key
end

-- The top-centre slot (the coin counter): centred under the top edge, shifted left when a key reaches it.
-- `keys` and `key` are Layout.Keys' positions and size. Returns its top-left.
function Layout.Top(fit: Fit, size: Vector2, keys: { Vector2 }, key: Vector2?): Vector2
	local margin, gap = Theme.Hud.Margin, Theme.Hud.Gap
	local keySize = key or Theme.Size.Key
	local x = (fit.Area.X - size.X) / 2
	local y = margin
	for _, at in keys do
		if at.Y < y + size.Y + gap and x + size.X + gap > at.X and at.X + keySize.X + gap > x then
			x = at.X - gap - size.X
		end
	end
	return Vector2.new(math.floor(math.max(margin, x)), y)
end

-- THE menu panel: Theme.Menu.Width wide (narrower on a narrower area), centred, clear of the Jump button at both
-- sides so it stays symmetric. On a phone it takes the full safe-area height (top to bottom); on a tablet or PC it
-- keeps Menu.Top above and one feedback slot below. Returns top-left and size.
function Layout.Panel(fit: Fit): (Vector2, Vector2)
	local menu = Theme.Menu
	local side = math.max(menu.Side, fit.Jump.X)
	local width = math.min(menu.Width, fit.Area.X - 2 * side)
	local x = math.floor((fit.Area.X - width) / 2)
	if fit.Phone then
		return Vector2.new(x, 0), Vector2.new(width, fit.Area.Y)
	end
	-- Leave one feedback slot below the panel, even before a reward arrives, so controls stay still.
	local bottom = math.max(menu.Bottom, Theme.Hud.Margin + Theme.Size.Display + Theme.Hud.Gap)
	local height = fit.Area.Y - menu.Top - bottom
	return Vector2.new(x, menu.Top), Vector2.new(width, height)
end

-- The share of the screen height, from the top, that notifications and the tutorial card stay in.
Layout.TopBand = 0.65

-- The most a toast or the guide card is wide: small, two thirds of a menu panel.
Layout.SmallWidth = math.floor(Theme.Menu.Width * 2 / 3)

-- The top band every device shares for notifications and the tutorial card: centred under the coin counter and
-- under an open menu's title band (so a toast never covers a menu title or its close key),
-- Layout.SmallWidth wide at most and never wider than the room between two key columns at each edge (so a phone's
-- edge keys stay clear). Returns its left x, its top y and its width.
local function band(fit: Fit): (number, number, number)
	local margin, gap = Theme.Hud.Margin, Theme.Hud.Gap
	local width =
		math.floor(math.min(Layout.SmallWidth, fit.Area.X - 2 * (margin + 2 * (Theme.Size.Key.X + gap))))
	local top = math.max(margin + Theme.Size.Display, Theme.Menu.Top + Theme.Menu.Band) + gap
	return math.floor((fit.Area.X - width) / 2), top, width
end

-- THE guide card (UI.Guide, the tutorial): small, at the top of the band (under the coin counter), centred,
-- Theme.Size.Row tall. Returns its top-left and size.
function Layout.Guide(fit: Fit): (Vector2, Vector2)
	local x, y, width = band(fit)
	return Vector2.new(x, y), Vector2.new(width, Theme.Size.Row)
end

-- The toast stack (notifications): small cards at the top, centred, newest at the bottom, stacking down from the
-- band's top (under the guide card while one is shown, `guide`) within the top Layout.TopBand share of the
-- screen. A toast is
-- Theme.Size.Display tall: two Small lines on its face. Returns the top-left of the last min(count, capacity)
-- toasts (oldest first), the toast size and the capacity (how many fit, at least one).
function Layout.Toasts(fit: Fit, count: number, guide: boolean?): ({ Vector2 }, Vector2, number)
	local gap = Theme.Hud.Gap
	local x, top, width = band(fit)
	if guide then
		top += Theme.Size.Row + gap
	end
	local height = Theme.Size.Display
	local capacity = math.max(1, math.floor((fit.Area.Y * Layout.TopBand - top + gap) / (height + gap)))
	local shown = math.clamp(count, 0, capacity)
	local positions = {}
	for index = 1, shown do
		positions[index] = Vector2.new(x, top + (index - 1) * (height + gap))
	end
	return positions, Vector2.new(width, height), capacity
end

export type Rect = { At: Vector2, Size: Vector2 }

-- THE guide pointer: a Theme.Size.RowIcon square arrow beside a target rect, on the first side (left, below,
-- above, right) that stays inside the area and clear of every `avoid` rect and the touch controls. A key boxed in
-- by others (a phone's key grid) gets it on its own top-left corner instead, pointing in at its centre, so it never
-- covers another key. Returns its top-left and the way it points in degrees (0 = right, the arrow's drawn
-- direction; 90 = down).
function Layout.Pointer(fit: Fit, target: Rect, avoid: { Rect }): (Vector2, number)
	local side, gap = Theme.Size.RowIcon, Theme.Hud.Gap
	local at, size = target.At, target.Size
	local middle = at + size / 2
	local candidates = {
		{ At = Vector2.new(at.X - gap - side, middle.Y - side / 2), Angle = 0 },
		{ At = Vector2.new(middle.X - side / 2, at.Y + size.Y + gap), Angle = -90 },
		{ At = Vector2.new(middle.X - side / 2, at.Y - gap - side), Angle = 90 },
		{ At = Vector2.new(at.X + size.X + gap, middle.Y - side / 2), Angle = 180 },
	}
	local blocked = table.clone(avoid)
	if fit.Touch then
		table.insert(blocked, { At = fit.Area - fit.Jump, Size = fit.Jump })
		-- The drawn stick, not its whole input frame: the arrow takes no taps, and a phone's left keys sit there.
		local stickAt, stickSize = Layout.Stick(fit)
		if stickAt and stickSize then
			table.insert(blocked, { At = stickAt, Size = stickSize })
		end
	end
	local square = Vector2.new(side, side)
	for _, candidate in candidates do
		local spot = candidate.At
		local free = spot.X >= 0
			and spot.Y >= 0
			and spot.X + side <= fit.Area.X
			and spot.Y + side <= fit.Area.Y
		for _, rect in blocked do
			if free and Layout.Overlaps(spot, square, rect.At, rect.Size) then
				free = false
			end
		end
		if free then
			return Vector2.new(math.floor(spot.X), math.floor(spot.Y)), candidate.Angle
		end
	end
	return at, 45
end

-- True when two rectangles (top-left, size) overlap.
function Layout.Overlaps(a: Vector2, aSize: Vector2, b: Vector2, bSize: Vector2): boolean
	return a.X < b.X + bSize.X and b.X < a.X + aSize.X and a.Y < b.Y + bSize.Y and b.Y < a.Y + aSize.Y
end

return Layout
