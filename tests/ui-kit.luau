--!nocheck
-- UI kit (src/client/UI, docs/design-system.md) headless: the Theme's floors (thumb-size targets and readable
-- text at the least kit scale, icon ids from the uploaded art), the HUD and menu geometry on the four device
-- profiles (inside the safe area, clear of the touch Jump button and thumbstick), then the real components
-- built into detached Lune instances and audited (Theme fonts, tap-size hit boxes, Kit tags, names the tutorial
-- and boot-to-menu rely on, press and click behaviour).
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Client = require("./lib/client")
local client = Client.new()
local Theme, Layout, UI = client.Theme, client.Layout, client.UI
local UDim2, Vector2 = roblox.UDim2, roblox.Vector2

local least = Theme.Scale.Range.X
local function px(design)
	return design * least
end

-- Theme floors: every tappable thing is a thumb target (>= 44 rendered px) and essential text stays >= 14 px at
-- the least kit scale; HUD keys are taps on both axes.
assert(px(Theme.Size.Tap) >= 44, "Tap under 44 px at the least scale")
assert(px(Theme.Size.Key.X) >= 44 and px(Theme.Size.Key.Y) >= 44, "HUD key under a tap")
-- A phone's smaller edge keys stay taps and keep their word legible at every phone scale.
for _, s in { least, 0.9, 1.2 } do
	local fit = Layout.Fit(Vector2.new(1600, 450) * s, Vector2.new(1600, 450) * s, true)
	local key = Layout.PhoneKey(fit)
	assert(key.X * fit.S >= 44 and key.Y * fit.S >= 44, "phone HUD key under a tap")
	local shrink = key.Y / Theme.Size.Key.Y
	assert(Theme.Text.Key * shrink * fit.S >= Theme.Text.Floor, "phone key text under the floor")
end
for role, size in Theme.Text do
	if role ~= "Floor" then
		assert(px(size) >= Theme.Text.Floor, `{role} text renders under {Theme.Text.Floor} px`)
	end
end
assert(Theme.Name == "Gumdrop")
-- Words are outlined in Ink: they read against it (WCAG AA for large text).
local function light(colour)
	local function channel(value)
		return if value <= 0.03928 then value / 12.92 else ((value + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * channel(colour.R) + 0.7152 * channel(colour.G) + 0.0722 * channel(colour.B)
end
for name, plate in Theme.Plates do
	local contrast = (light(plate.Text) + 0.05) / (light(Theme.Colour.Ink) + 0.05)
	assert(contrast >= 3, `{name}: its text is hard to read`)
end
for variant, plate in Theme.Variant do
	assert(Theme.Plates[plate], `variant {variant} has no plate`)
end

-- Icons and painted parts are the uploaded house art: every id matches an entry in an assets/source/ui kit's roblox-ids.json.
local uploaded = {}
for _, kit in { "shop", "social", "plates", "icons" } do
	for _, id in serde.decode("json", fs.readFile(`assets/source/ui/{kit}/roblox-ids.json`)) do
		uploaded[id] = true
	end
end
for name, id in Theme.Icon do
	assert(uploaded[id], `Theme.Icon.{name} {id} is not an uploaded house image`)
end
for name, art in Theme.Art do
	assert(uploaded[art.Image], `Theme.Art.{name} {art.Image} is not an uploaded house image`)
end

-- Geometry on the device matrix (qa/devices.json): safe-area size and full screen in rendered px.
local devices = {
	{ name = "phone (notch)", area = Vector2.new(750, 311), screen = Vector2.new(844, 390), touch = true },
	-- Measured by boot-to-menu on 2026-12-03: iPhone 17 Pro and Samsung Galaxy S22 Ultra (the Android profile).
	{ name = "iphone 17 pro", area = Vector2.new(750, 324), screen = Vector2.new(874, 402), touch = true },
	{ name = "android profile", area = Vector2.new(678, 281), screen = Vector2.new(678, 339), touch = true },
	{ name = "android small", area = Vector2.new(640, 324), screen = Vector2.new(640, 360), touch = true },
	{ name = "tablet", area = Vector2.new(1024, 714), screen = Vector2.new(1024, 768), touch = true },
	{ name = "pc", area = Vector2.new(1920, 1022), screen = Vector2.new(1920, 1080), touch = false },
	{
		name = "pc small window",
		area = Vector2.new(1100, 560),
		screen = Vector2.new(1100, 620),
		touch = false,
	},
}
local KEYS = #client.HudKeys
for _, device in devices do
	-- Roblox's bar over the area is 58 px tall (34 on an iPad).
	local bar = if device.touch and device.area.Y > 600 then 34 else 58
	local fit = Layout.Fit(device.area, device.screen, device.touch, 0, bar)
	assert(fit.S >= Theme.Scale.Range.X and fit.S <= Theme.Scale.Range.Y)
	local keys, key = Layout.Keys(fit, KEYS)
	assert(#keys == KEYS, `{device.name} lost keys`)
	local jumpAt = fit.Area - fit.Jump
	local thumbAt, thumbSize = Layout.Thumb(fit)
	local stickAt, stickSize = Layout.Stick(fit)
	assert(fit.Phone == (device.area.Y < Theme.Scale.Phone), `{device.name} phone flag`)
	for index, at in keys do
		local label = `{device.name} key {index}`
		assert(
			at.X >= -fit.Inset / 2
				and at.Y >= 0
				and at.X + key.X <= fit.Area.X + fit.Inset / 2
				and at.Y + key.Y <= fit.Area.Y,
			`{label} is under the notch`
		)
		assert(key.Y * fit.S >= 44, `{label} under a tap`)
		if device.touch then
			assert(not Layout.Overlaps(at, key, jumpAt, fit.Jump), `{label} under the Jump button`)
			assert(not Layout.Overlaps(at, key, stickAt, stickSize), `{label} over the thumbstick pad`)
			if not fit.Phone then
				assert(not Layout.Overlaps(at, key, thumbAt, thumbSize), `{label} under the thumbstick`)
			end
		end
		if fit.Phone then
			-- Phone keys keep to the top corners: over the middle of the screen, where a notch and the thumbs are.
			if index <= 2 or (index > math.ceil(KEYS / 2) and index <= math.ceil(KEYS / 2) + 2) then
				assert((bar + (at.Y + key.Y) * fit.S) <= device.screen.Y * 0.37, `{label} is too low`)
			end
			local centre = at.X + key.X / 2
			assert(
				centre < fit.Area.X / 3 or centre > fit.Area.X * 2 / 3,
				`{label} sits in the middle of the screen`
			)
		end
		for other = index + 1, #keys do
			assert(not Layout.Overlaps(at, key, keys[other], key), `{label} overlaps key {other}`)
		end
	end
	local pill = Vector2.new(Theme.Size.DisplayWidth, Theme.Size.Display)
	local top = Layout.Top(fit, pill)
	assert(
		top.X >= 0 and top.X + pill.X <= fit.Area.X + fit.Inset / 2,
		`{device.name} counter leaves the area`
	)
	for index, at in keys do
		assert(not Layout.Overlaps(top, pill, at, key), `{device.name} counter overlaps key {index}`)
	end
	assert(top.Y * fit.S >= -bar, `{device.name} counter over the screen's top edge`)
	assert(top.X > fit.Area.X * 0.6, `{device.name} counter in the notifications' way`)
	if device.touch then
		assert(
			not Layout.Overlaps(top, pill, thumbAt, thumbSize),
			`{device.name} counter under the thumbstick`
		)
	end
end
-- The iPhone splits the keys between its top corners, from the edge inwards (the first half right); a PC keeps one column.
local phoneFit = Layout.Fit(devices[2].area, devices[2].screen, true)
local phoneKeys, phoneSize = Layout.Keys(phoneFit, KEYS)
local right = math.ceil(KEYS / 2)
assert(phoneKeys[1].X + phoneSize.X > phoneFit.Area.X, "iphone right keys do not reach for the edge")
assert(phoneKeys[right + 1].X < 0, "iphone left keys do not reach for the edge")
assert(
	phoneKeys[2].X < phoneKeys[1].X and phoneKeys[2].Y == phoneKeys[1].Y,
	"iphone keys are not side by side"
)
local pcKeys = Layout.Keys(Layout.Fit(devices[6].area, devices[6].screen, false), KEYS)
assert(pcKeys[1].X == pcKeys[KEYS].X, "pc keys wrap needlessly")
assert(Layout.JumpPx(Vector2.new(844, 390), true) == Theme.Touch.Jump.Small)
assert(Layout.JumpPx(Vector2.new(1024, 768), true) == Theme.Touch.Jump.Large)
assert(Layout.JumpPx(Vector2.new(1024, 768), false) == Vector2.zero)

-- An open menu on the four devices: nothing leaves the area, overlaps or falls under a readable, tappable size, whatever
-- the number of cards and rows, and what fits no page is on the next one.
local function within(rect, area, label)
	assert(
		rect.At.X >= 0
			and rect.At.Y >= 0
			and rect.At.X + rect.Size.X <= area.X + 1e-3
			and rect.At.Y + rect.Size.Y <= area.Y + 1e-3,
		`{label} leaves the menu`
	)
end
for name, device in Client.Devices do
	local fit = Layout.Fit(device.menu, device.screen, name ~= "pc", 108)
	do
		local window = Layout.Window(fit, true)
		for part, rect in window do
			within(rect, fit.Area, `{name} {part}`)
		end
		assert(window.Band.At.X >= fit.Core, `{name}: the title is under Roblox's buttons`)
		assert(window.Rail.At.X + window.Rail.Size.X <= window.Body.At.X, `{name}: tabs over the body`)
		assert(window.Body.At.Y + window.Body.Size.Y <= window.Foot.At.Y, `{name}: body over the footer`)
		-- Four tabs, the most a menu has, stand in the rail.
		assert(4 * Theme.Size.Tap + 3 * Theme.Menu.Gap <= window.Rail.Size.Y, `{name}: tabs leave the rail`)
		local area = window.Body.Size
		for count = 1, 60 do
			for _, kind in { "Card", "Small", "Whole" } do
				local across, down, size = Layout.Grid(area, count, kind)
				local least = Theme.Menu[kind]
				assert(size.X >= least.X and size.Y >= least.Y, `{name}: {count} cards of {size}`)
				local gap = Theme.Menu.Gap
				within({
					At = Vector2.zero,
					Size = Vector2.new(across * (size.X + gap) - gap, down * (size.Y + gap) - gap),
				}, area, `{name}: {count} cards`)
			end
			for _, dense in { false, true } do
				local fits, height = Layout.Stack(area.Y, count, dense)
				local shown = math.min(fits, count)
				assert(height * fit.S >= 44, `{name}: rows of {height}`)
				assert(
					shown * (height + Theme.Menu.Gap) - Theme.Menu.Gap <= area.Y,
					`{name}: rows leave the body`
				)
			end
		end
	end
	-- One big card beside the others: everything inside the body, nothing over anything.
	local area = Layout.Window(fit, true).Body.Size
	for count, hero in { [3] = 3, [4] = 1, [7] = 7 } do
		local most, rects = Layout.Cards(area, count, if count == 7 then "Whole" else "Card", hero)
		assert(most >= count and #rects == count, `{name}: {count} cards do not fit one page`)
		for index, rect in rects do
			within(rect, area, `{name}: card {index} of {count}`)
			assert(
				index == hero or rect.Size.X < rects[hero].Size.X,
				`{name}: the big card is not the biggest`
			)
			for other = index + 1, count do
				assert(
					not Layout.Overlaps(rect.At, rect.Size, rects[other].At, rects[other].Size),
					`{name}: cards {index} and {other} overlap`
				)
			end
		end
	end
end

-- Components in detached instances: names, Theme fonts and sizes, tap-size hit boxes, Kit tags.
local clicks = 0
local props = {
	Name = "ShopButton",
	Size = "Key",
	Icon = "Shop",
	Text = "Shop",
	Badge = true,
	Enabled = true,
	OnClick = function()
		clicks += 1
	end,
}
local key = UI.Button.new(props)
assert(key.Instance.Name == "ShopButton" and key.Instance:IsA("GuiButton"))
assert(key.Instance.Size == UDim2.fromOffset(Theme.Size.Key.X, Theme.Size.Key.Y))
assert(key.Instance:FindFirstChild("Badge", true).Visible, "news dot hidden")
assert(key.Instance:FindFirstChild("Label", true).Text == "SHOP")
Client.Audit(key.Instance, Theme)
client.Handlers[key.Instance].Activated()
assert(clicks == 1, "click not delivered")
props.Badge, props.Enabled = false, false
key:Update(props)
assert(not key.Instance:FindFirstChild("Badge", true).Visible, "news dot not cleared")
client.Handlers[key.Instance].Activated()
assert(clicks == 1, "a disabled key still clicks")
-- A press scales the drawn key, never the hit box, and repaints its face darker.
local face = key.Instance:FindFirstChild("Plate", true)
props.Enabled = true
key:Update(props)
local idle = face.ImageColor3
client.Handlers[key.Instance].MouseButton1Down()
assert(face.ImageColor3 ~= idle, "a press does not darken the face")
assert(math.abs(key.Instance.Body.PressScale.Scale - Theme.Look.PressScale) < 1e-6)
client.Handlers[key.Instance].MouseButton1Up()
assert(face.ImageColor3 == idle and key.Instance.Body.PressScale.Scale == 1)
key:Destroy()

local close = UI.Button.new({ Size = "Close", OnClick = function() end })
assert(close.Instance.Size == UDim2.fromOffset(Theme.Size.Tap, Theme.Size.Tap), "close hit box under a tap")
close:Destroy()
for _, size in { "S", "M", "L", "Tab" } do
	local extent = client.Load("src/client/UI/Components/Button").Extent(size)
	assert(extent.X >= Theme.Size.Tap and extent.Y >= Theme.Size.Tap, `{size} button under a tap`)
end

local cash = UI.Display.new({ Name = "Cash", Icon = "Coin", Text = "..." })
assert(cash.Instance.Name == "CashDisplay")
local value = cash.Instance:FindFirstChild("Cash", true)
assert(value and value:IsA("TextLabel") and value.Text == "...", "boot-to-menu finds the Cash label")
cash:SetText("120")
assert(value.Text == "120")
Client.Audit(cash.Instance, Theme)

-- A kit screen: the safe area (never under the notch), the Dock laying keys and the counter out.
local root = UI.Mount("Hud", Theme.Layer.Hud)
local gui = root.Gui
assert(gui.ScreenInsets == roblox.Enum.ScreenInsets.CoreUISafeInsets and gui.IgnoreGuiInset == false)
assert(math.abs(root.Frame.KitScale.Scale - root.Fit.S) < 1e-6)
local dock = UI.Dock.new({ Root = root, Top = cash })
local gift = UI.Button.new({ Name = "GiftButton", Size = "Key", Icon = "Gift", Text = "5:00" })
dock:Add(gift)
assert(gift.Instance.Parent == root.Frame and cash.Instance.Parent == root.Frame)
local expected = (Layout.Keys(root.Fit, 1))[1]
assert(gift.Instance.Position == UDim2.fromOffset(expected.X, expected.Y), "Dock did not place its key")
dock:Destroy()
root:Destroy()

-- The menu shell on a phone: cards to pick from, one main action, pages instead of scrolling (tests/menus.luau builds
-- the real menus).
local phone = Client.Devices.phone
client.MenuFit = Layout.Fit(phone.menu, phone.screen, true, 108)
-- The big card's name is whole whatever its letters: how wide each reads at 36, measured in the engine.
for name, wide in { ["Magic Wand"] = 215, ["Golden Crown"] = 260, ["Speed Boots"] = 214, ["Red Hat"] = 133 } do
	for width = 170, 320, 10 do
		local card = UI.Card.new(
			{ Name = "Item", Title = name, Hero = true, Width = width, Height = 320 },
			function() end
		)
		local size = card.Instance:FindFirstChild("Title", true).TextSize
		assert(wide * size / 36 <= width - 2 * Theme.Look.Frame, `{name} is cut on a card of {width}`)
		card:Destroy()
	end
end

local closed, acted = false, nil
local shell = UI.Shell.new({
	Name = "Shop",
	Title = "Shop",
	OnClose = function()
		closed = true
	end,
})
local cards = {}
for index = 1, 6 do
	cards[index] = {
		Name = `Item{index}`,
		Icon = "Star",
		Title = `Item {index}`,
		Price = tostring(index),
		Was = "9",
		Tag = "-30%",
		Selected = index == 2,
		About = `Item {index}`,
		Note = "Rare",
		Action = {
			Name = "Buy",
			Text = "Buy",
			OnClick = function()
				acted = index
			end,
		},
	}
end
shell:Render({
	Cards = cards,
	Wallet = "26",
	Tabs = { { Name = "Items", Icon = "Hat" }, { Name = "Coins", Badge = true } },
	Tab = "Items",
})
local modal = shell.Gui
assert(modal.DisplayOrder == Theme.Layer.Modal and not modal.Enabled)
assert(modal.ScreenInsets == roblox.Enum.ScreenInsets.DeviceSafeInsets, "the menu leaves the top bar empty")
shell:Open()
assert(modal.Enabled)
Client.Audit(modal, Theme)
local function part(name)
	return modal:FindFirstChild(name, true)
end
assert(part("Balance").Text == "26" and part("Count").Text == "1 / 2", "four cards a page on a phone")
assert(part("Item4") and not part("Item5"), "the first page")
assert(part("Tab_Items") and part("Tab_Coins"):FindFirstChild("Badge", true).Visible, "the tabs")
assert(
	part("About").Text == "ITEM 2"
		and part("Item2"):FindFirstChild("Frame", true).Image == Theme.Art.FrameOn.Image,
	"put forward"
)
client.Tap(part("Item3"))
assert(
	part("About").Text == "ITEM 3"
		and part("Item2"):FindFirstChild("Frame", true).Image == Theme.Art.Frame.Image,
	"select"
)
client.Tap(part("Buy"))
assert(acted == 3, "the main action is not the selected card's")
client.Tap(part("Next"))
assert(part("Item5") and not part("Item4") and part("About").Text == "ITEM 5", "the next page")
assert(not part("Next").Active and part("Previous").Active, "no page after the last")
for _, object in modal:GetDescendants() do
	assert(not object:IsA("ScrollingFrame"), "a menu never scrolls")
end
-- Rows: same names keep their instances; too many turn into pages.
local rows = {}
for index = 1, 9 do
	rows[index] = { Name = `Row{index}`, Title = `Row {index}`, Progress = { Share = 0.5, Text = "1 / 2" } }
end
shell:Render({ Rows = rows })
assert(not part("Item5") and part("Row1") and not part("Row9") and part("Pager").Visible, "rows in pages")
local kept = part("Row1")
shell:Render({ Rows = { rows[1] } })
assert(part("Row1") == kept and not part("Row2") and not part("Pager").Visible, "rows not matched by name")
Client.Audit(modal, Theme)
client.Tap(part("Close"))
assert(closed, "close key does not close")
shell:Destroy()

print(
	"PASS ui-kit: Theme floors and icons, HUD geometry on 7 profiles, menu geometry on 4 devices, Button/Card/Display/Dock/Row/Shell built and audited"
)
return true
