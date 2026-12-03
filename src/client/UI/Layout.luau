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

-- The HUD key grid: `count` keys of Theme.Size.Key down the right edge, as many rows as fit above the Jump
-- zone, centred in that band; extra keys start another column to the left. Returns each key's top-left.
function Layout.Keys(fit: Fit, count: number): { Vector2 }
	local key, gap, margin = Theme.Size.Key, Theme.Hud.Gap, Theme.Hud.Margin
	local top = margin
	local bottom = fit.Area.Y - margin - (if fit.Jump.Y > 0 then fit.Jump.Y + gap else 0)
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
		positions[index] = Vector2.new(
			fit.Area.X - margin - key.X - column * (key.X + gap),
			math.floor(first + row * (key.Y + gap))
		)
	end
	return positions
end

-- The top-centre slot (the coin counter): centred under the top edge, shifted left when the key grid reaches it.
-- `keys` are Layout.Keys positions. Returns its top-left.
function Layout.Top(fit: Fit, size: Vector2, keys: { Vector2 }): Vector2
	local margin, gap = Theme.Hud.Margin, Theme.Hud.Gap
	local x = (fit.Area.X - size.X) / 2
	local y = margin
	for _, key in keys do
		if key.Y < y + size.Y + gap and x + size.X + gap > key.X then
			x = key.X - gap - size.X
		end
	end
	return Vector2.new(math.floor(math.max(margin, x)), y)
end

-- THE menu panel: Theme.Menu.Width wide (narrower on a narrower area), with room for reward feedback below,
-- centred, and clear of the Jump button at both sides so it stays symmetric. Returns top-left and size.
function Layout.Panel(fit: Fit): (Vector2, Vector2)
	local menu = Theme.Menu
	local side = math.max(menu.Side, fit.Jump.X)
	local width = math.min(menu.Width, fit.Area.X - 2 * side)
	-- Leave one feedback slot below the panel, even before a reward arrives, so controls stay still.
	local bottom = math.max(menu.Bottom, Theme.Hud.Margin + Theme.Size.Display + Theme.Hud.Gap)
	local height = fit.Area.Y - menu.Top - bottom
	return Vector2.new(math.floor((fit.Area.X - width) / 2), menu.Top), Vector2.new(width, height)
end

-- The toast stack (notifications): toasts low on the screen, newest at the bottom, centred and kept inside the
-- free band: right of the thumbstick's input frame and left of the Jump button on touch, left of the HUD key
-- column, and under the Jump zone's top on touch (the HUD keys stay above it) or in the lower half without
-- touch. A toast is Theme.Menu.Width wide at most (narrower in a narrower band) and Theme.Size.Display tall: two
-- Small lines on its face. Returns the top-left of the last min(count, capacity) toasts (oldest first), the
-- toast size and the capacity (how many fit, at least one).
function Layout.Toasts(fit: Fit, count: number): ({ Vector2 }, Vector2, number)
	local margin, gap = Theme.Hud.Margin, Theme.Hud.Gap
	local thumbAt, thumbSize = Layout.Thumb(fit)
	local left = margin + (if thumbAt and thumbSize then thumbAt.X + thumbSize.X else 0)
	local right = fit.Area.X - margin - math.max(fit.Jump.X, Theme.Size.Key.X + gap)
	local width = math.floor(math.min(Theme.Menu.Width, right - left))
	local height = Theme.Size.Display
	local x = math.floor(math.clamp((fit.Area.X - width) / 2, left, right - width))
	local bottom = fit.Area.Y - margin
	local ceiling = if fit.Touch then bottom - fit.Jump.Y else fit.Area.Y / 2
	local capacity = math.max(1, math.floor((bottom - ceiling + gap) / (height + gap)))
	local shown = math.clamp(count, 0, capacity)
	local positions = {}
	for index = 1, shown do
		local fromBottom = shown - index + 1
		positions[index] = Vector2.new(x, math.floor(bottom - fromBottom * height - (fromBottom - 1) * gap))
	end
	return positions, Vector2.new(width, height), capacity
end

-- THE guide card (UI.Guide, the tutorial): one toast slot wide (Layout.Toasts: right of the thumbstick, left of
-- the Jump button and the HUD keys, under the Jump zone's top on touch), Theme.Size.Row tall, standing on the
-- band's bottom edge. Returns its top-left and size.
function Layout.Guide(fit: Fit): (Vector2, Vector2)
	local positions, size = Layout.Toasts(fit, 1)
	local height = Theme.Size.Row
	return Vector2.new(positions[1].X, positions[1].Y + size.Y - height), Vector2.new(size.X, height)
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
		local thumbAt, thumbSize = Layout.Thumb(fit)
		if thumbAt and thumbSize then
			table.insert(blocked, { At = thumbAt, Size = thumbSize })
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
			return spot, candidate.Angle
		end
	end
	return at, 45
end

-- True when two rectangles (top-left, size) overlap.
function Layout.Overlaps(a: Vector2, aSize: Vector2, b: Vector2, bSize: Vector2): boolean
	return a.X < b.X + bSize.X and b.X < a.X + aSize.X and a.Y < b.Y + bSize.Y and b.Y < a.Y + aSize.Y
end

return Layout
