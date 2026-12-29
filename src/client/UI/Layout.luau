--!strict

-- Pure kit geometry (tested in tests/ui-kit.luau): the kit scale, the HUD key grid and what an open menu's window
-- holds. Areas are the safe area (no notch, no top bar) in design px unless named Px.
local Theme = require(script.Parent.Theme)
local Types = require(script.Parent.Types)

local Layout = {}

export type Rect = { At: Vector2, Size: Vector2 }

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

-- `corePx`: how much of the area's top-left corner Roblox's own buttons take, `barPx`: how tall their bar over the area is
-- (none by default).
function Layout.Fit(areaPx: Vector2, screenPx: Vector2, touch: boolean, corePx: number?, barPx: number?): Fit
	local s = Layout.Scale(areaPx)
	return {
		S = s,
		Area = areaPx / s,
		Phone = areaPx.Y < Theme.Scale.Phone,
		Touch = touch,
		Jump = Layout.JumpPx(screenPx, touch) / s,
		Core = (corePx or 0) / s,
		Bar = (barPx or 0) / s,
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

-- The coin counter's place: the top right corner, in the bar of Roblox's own buttons (where an open menu has it too), so
-- it is over the keys and the top centre stays free for notifications. Returns its top-left.
function Layout.Top(fit: Fit, size: Vector2): Vector2
	return Vector2.new(
		math.floor(fit.Area.X - Theme.Hud.Margin - size.X),
		-fit.Bar + math.max(Theme.Space.XS, math.floor((fit.Bar - size.Y) / 2))
	)
end

-- THE menu window over the device's safe area: the header band (its title starts right of Roblox's own buttons), the
-- rail of tabs, the body and the footer under it. Without tabs the body takes the rail's room.
export type Window = { Band: Rect, Rail: Rect, Body: Rect, Foot: Rect }
function Layout.Window(fit: Fit, tabs: boolean): Window
	local menu, tap = Theme.Menu, Theme.Size.Tap
	local top = menu.Band + menu.Gap
	local foot = fit.Area.Y - menu.Bottom - tap
	local left = menu.Side + (if tabs then menu.Rail + menu.Gap else 0)
	local width = fit.Area.X - menu.Side - left
	local start = math.max(menu.Side, fit.Core + menu.Gap)
	return {
		Band = {
			At = Vector2.new(start, 0),
			Size = Vector2.new(fit.Area.X - menu.Side - start, menu.Band),
		},
		-- Down to the footer's strip.
		Rail = {
			At = Vector2.new(menu.Side, top),
			Size = Vector2.new(menu.Rail, foot - menu.Gap / 2 - top),
		},
		Body = { At = Vector2.new(left, top), Size = Vector2.new(width, foot - menu.Gap - top) },
		Foot = { At = Vector2.new(left, foot), Size = Vector2.new(width, tap) },
	}
end

-- The cards of one page: the columns and rows that make them largest while all fit (a single line unless more are clearly
-- better), else as many as fit at their least size. Returns columns, rows and a card's size.
function Layout.Grid(
	area: Vector2,
	count: number,
	size: (Types.CardSize | "Beside")?
): (number, number, Vector2)
	local menu = Theme.Menu
	local gap = menu.Gap
	local least: Vector2 = (menu :: any)[size or "Card"]
	local function cell(across: number, down: number): Vector2
		local width = math.floor((area.X - gap * (across - 1)) / across)
		local height = math.floor((area.Y - gap * (down - 1)) / down)
		return Vector2.new(width, math.min(height, math.floor(width * menu.Tall)))
	end
	local mostAcross = math.max(1, (area.X + gap) // (least.X + gap))
	local mostDown = math.max(1, (area.Y + gap) // (least.Y + gap))
	local wanted = if size == "Whole" or size == "Beside" then count else math.max(count, menu.Fill - 1)
	local across, down, best = mostAcross, mostDown, 0
	if wanted <= mostAcross * mostDown then
		for rows = 1, mostDown do
			local columns = math.ceil(wanted / rows)
			local card = cell(columns, rows)
			local art = math.min(card.X, card.Y - 2 * Theme.Size.CardText)
			-- A hole in the last line counts against it.
			art *= wanted / (columns * rows)
			if columns <= mostAcross and art > best * 1.2 then
				across, down, best = columns, rows, art
			end
		end
	end
	return across, down, cell(across, down)
end

-- Where a page of cards go: as Grid lays them out, or with one big card (`hero`, the first or the last) as tall as the page
-- beside the others when they all fit. Returns how many fit a page and each one's place, in order.
function Layout.Cards(area: Vector2, count: number, size: Types.CardSize?, hero: number?): (number, { Rect })
	local gap = Theme.Menu.Gap
	local rects: { Rect } = {}
	local wide = math.floor(area.X * Theme.Menu.Hero)
	local tall = math.min(area.Y, math.floor(wide * Theme.Menu.HeroTall))
	local above = math.floor((area.Y - tall) / 2)
	local rest = Vector2.new(area.X - wide - gap, tall)
	local function fill(
		from: number,
		total: number,
		room: Vector2,
		lower: number,
		least: (Types.CardSize | "Beside")?
	): number
		local across, down, cell = Layout.Grid(room, total, least)
		-- Short cards stand in the middle of the page.
		local used = math.min(down, math.ceil(total / across))
		local top = lower + math.floor((room.Y - used * (cell.Y + gap) + gap) / 2)
		for index = 0, math.min(total, across * down) - 1 do
			table.insert(rects, {
				At = Vector2.new(
					from + index % across * (cell.X + gap),
					top + index // across * (cell.Y + gap)
				),
				Size = cell,
			})
		end
		return across * down
	end
	if hero and (hero == 1 or hero == count) and count > 1 then
		local beside: Types.CardSize | "Beside" = if size and size ~= "Card" then size else "Beside"
		local across, down = Layout.Grid(rest, count - 1, beside)
		if across * down >= count - 1 then
			fill(if hero == 1 then wide + gap else 0, count - 1, rest, above, beside)
			table.insert(rects, hero, {
				At = Vector2.new(if hero == 1 then 0 else rest.X + gap, above),
				Size = Vector2.new(wide, tall),
			})
			return count, rects
		end
	end
	return fill(0, count, area, 0, size), rects
end

-- The rows of one page in `height`: how many fit at their least height, and how tall each one is then.
function Layout.Stack(height: number, count: number, dense: boolean?): (number, number)
	local row, gap = Theme.Menu.Row, Theme.Menu.Gap
	local least = if dense then row.Dense else row.Least
	local fits = math.max(1, (height + gap) // (least + gap))
	local shown = math.clamp(count, 1, fits)
	-- A dense list keeps one row height on every page.
	local share = (height - gap * ((if dense then fits else shown) - 1)) / (if dense then fits else shown)
	return fits, math.floor(math.min(share, if dense then row.Least else row.Most))
end

-- The share of the screen height, from the top, that notifications and the tutorial card stay in.
Layout.TopBand = 0.45

-- The slots notifications and the tutorial card share: at the very top, centred, level with Roblox's own buttons and
-- between them and the coin counter, clear of two key columns at each edge. Returns their left x, top y and width.
local function band(fit: Fit): (number, number, number)
	local margin, gap = Theme.Hud.Margin, Theme.Hud.Gap
	local key = if fit.Phone then Layout.PhoneKey(fit) else Theme.Size.Key
	local side = math.max(margin + 2 * (key.X + gap), margin + Theme.Size.DisplayWidth + gap, fit.Core + gap)
	local width = math.floor(math.min(Theme.Size.Toast.X, fit.Area.X - 2 * side))
	return math.floor((fit.Area.X - width) / 2), Theme.Space.XS, width
end

-- THE guide card (UI.Guide, the tutorial): in the first slot, Theme.Size.Guide tall. Returns its top-left and size.
function Layout.Guide(fit: Fit): (Vector2, Vector2)
	local x, y, width = band(fit)
	return Vector2.new(x, y), Vector2.new(width, Theme.Size.Guide)
end

-- The toast stack (notifications): from the first slot down (under the guide card while one is shown, `guide`), newest
-- lowest, within the top Layout.TopBand share of the screen. Returns the top-left of the last min(count, capacity) slots
-- (oldest first), their size (a toast is as wide as its words, centred in its slot) and the capacity (at least one).
-- Over an open menu (`menu`) there is one, on the header, never on the player's coins; a phone's header has no room beside
-- its title, so there it takes the title's place: its slot starts where the title does (the last value: true).
function Layout.Toasts(
	fit: Fit,
	count: number,
	guide: boolean?,
	menu: boolean?
): ({ Vector2 }, Vector2, number, boolean?)
	local gap, height = Theme.Hud.Gap, Theme.Size.Toast.Y
	local x, top, width = band(fit)
	if menu then
		local wallet = fit.Area.X
			- Theme.Menu.Side
			- Theme.Size.Tap
			- 2 * Theme.Space.M
			- Theme.Size.DisplayWidth
		if fit.Phone then
			local start = math.max(Theme.Menu.Side, fit.Core + Theme.Menu.Gap) - Theme.Space.S
			local room = Vector2.new(math.floor(math.min(width, wallet - gap - start)), height)
			return if count > 0 then { Vector2.new(start, top) } else {}, room, 1, true
		end
		local at = Vector2.new(math.min(x, math.floor(wallet - gap - width)), top)
		return if count > 0 then { at } else {}, Vector2.new(width, height), 1
	end
	if guide then
		top += Theme.Size.Guide + gap
	end
	local capacity = math.max(1, math.floor((fit.Area.Y * Layout.TopBand - top + gap) / (height + gap)))
	local positions = {}
	for index = 1, math.clamp(count, 0, capacity) do
		positions[index] = Vector2.new(x, top + (index - 1) * (height + gap))
	end
	return positions, Vector2.new(width, height), capacity
end

-- THE guide pointer: a Theme.Size.Pointer square arrow beside a target rect, on the first side (left, below,
-- above, right) that stays inside the area and clear of every `avoid` rect and the touch controls. A key boxed in
-- by others (a phone's key grid) gets it on its own top-left corner instead, pointing in at its centre, so it never
-- covers another key. Returns its top-left and the way it points in degrees (0 = right, the arrow's drawn
-- direction; 90 = down).
function Layout.Pointer(fit: Fit, target: Rect, avoid: { Rect }): (Vector2, number)
	local side, gap = Theme.Size.Pointer, Theme.Hud.Gap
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
