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

-- THE menu panel: Theme.Menu.Width wide (narrower on a narrower area), the full height between Top and Bottom,
-- centred, and clear of the Jump button at both sides so it stays symmetric. Returns top-left and size.
function Layout.Panel(fit: Fit): (Vector2, Vector2)
	local menu = Theme.Menu
	local side = math.max(menu.Side, fit.Jump.X)
	local width = math.min(menu.Width, fit.Area.X - 2 * side)
	local height = fit.Area.Y - menu.Top - menu.Bottom
	return Vector2.new(math.floor((fit.Area.X - width) / 2), menu.Top), Vector2.new(width, height)
end

-- True when two rectangles (top-left, size) overlap.
function Layout.Overlaps(a: Vector2, aSize: Vector2, b: Vector2, bSize: Vector2): boolean
	return a.X < b.X + bSize.X and b.X < a.X + aSize.X and a.Y < b.Y + bSize.Y and b.Y < a.Y + aSize.Y
end

return Layout
