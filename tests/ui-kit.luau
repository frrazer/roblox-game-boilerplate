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
for _, colour in Theme.Menu.Colours do
	assert(Theme.Plates[colour], `menu colour {colour} has no plate`)
end
for variant, plate in Theme.Variant do
	assert(Theme.Plates[plate], `variant {variant} has no plate`)
end

-- Icons are the uploaded house art: every id matches an entry in an assets/source/ui kit's roblox-ids.json.
local uploaded = {}
for _, kit in { "shop", "social", "promo" } do
	for _, id in serde.decode("json", fs.readFile(`assets/source/ui/{kit}/roblox-ids.json`)) do
		uploaded[id] = true
	end
end
for name, id in Theme.Icon do
	assert(uploaded[id], `Theme.Icon.{name} {id} is not an uploaded house image`)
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
	local fit = Layout.Fit(device.area, device.screen, device.touch)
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
			at.X >= 0 and at.Y >= 0 and at.X + key.X <= fit.Area.X and at.Y + key.Y <= fit.Area.Y,
			`{label} leaves the safe area`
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
			-- Phone keys hug the edges: no key centre in the middle third of the screen's width.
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
	local top = Layout.Top(fit, pill, keys, key)
	assert(
		top.X - Theme.Size.DisplayOut >= 0 and top.X + pill.X <= fit.Area.X,
		`{device.name} counter leaves the area`
	)
	for index, at in keys do
		assert(not Layout.Overlaps(top, pill, at, key), `{device.name} counter overlaps key {index}`)
	end
	assert(math.abs(top.X + pill.X / 2 - fit.Area.X / 2) <= 1, `{device.name} counter off the top centre`)
	if device.touch then
		assert(
			not Layout.Overlaps(top, pill, thumbAt, thumbSize),
			`{device.name} counter under the thumbstick`
		)
	end
	local panelAt, panelSize = Layout.Panel(fit)
	assert(
		panelAt.X >= Theme.Menu.Side and panelAt.X + panelSize.X <= fit.Area.X - Theme.Menu.Side,
		`{device.name} panel width`
	)
	assert(
		panelSize.X <= Theme.Menu.Width and panelAt.Y + panelSize.Y <= fit.Area.Y,
		`{device.name} panel size`
	)
	if fit.Phone then
		assert(panelAt.Y == 0 and panelSize.Y == fit.Area.Y, `{device.name} phone panel is not full height`)
	end
	if device.touch then
		assert(
			not Layout.Overlaps(panelAt, panelSize, jumpAt, fit.Jump),
			`{device.name} panel over the Jump button`
		)
	end
end
-- The iPhone splits the keys into one column at each edge (the first half right above Jump, the rest left above the
-- stick); a PC keeps one column.
local phoneFit = Layout.Fit(devices[2].area, devices[2].screen, true)
local phoneKeys, phoneSize = Layout.Keys(phoneFit, KEYS)
local right = math.ceil(KEYS / 2)
for index, at in phoneKeys do
	assert(at.X == phoneKeys[if index <= right then 1 else KEYS].X, `iphone key {index} is out of its column`)
end
assert(phoneKeys[1].X + phoneSize.X == phoneFit.Area.X - Theme.Hud.Margin, "iphone right column off the edge")
assert(phoneKeys[KEYS].X == Theme.Hud.Margin, "iphone left column off the edge")
local pcKeys = Layout.Keys(Layout.Fit(devices[6].area, devices[6].screen, false), KEYS)
assert(pcKeys[1].X == pcKeys[KEYS].X, "pc keys wrap needlessly")
assert(Layout.JumpPx(Vector2.new(844, 390), true) == Theme.Touch.Jump.Small)
assert(Layout.JumpPx(Vector2.new(1024, 768), true) == Theme.Touch.Jump.Large)
assert(Layout.JumpPx(Vector2.new(1024, 768), false) == Vector2.zero)

-- Components in detached instances: names, Theme fonts and sizes, tap-size hit boxes, Kit tags.
local clicks = 0
local props = {
	Name = "ShopButton",
	Size = "Key",
	Icon = "Shop",
	Text = "Shop",
	Variant = "Gold",
	Badge = "SALE" :: string?,
	Enabled = true,
	OnClick = function()
		clicks += 1
	end,
}
local key = UI.Button.new(props)
assert(key.Instance.Name == "ShopButton" and key.Instance:IsA("GuiButton"))
assert(key.Instance.Size == UDim2.fromOffset(Theme.Size.Key.X, Theme.Size.Key.Y))
assert(key.Instance:FindFirstChild("Badge", true).Visible, "SALE badge hidden")
assert(key.Instance:FindFirstChild("Label", true).Text == "Shop")
Client.Audit(key.Instance, Theme)
client.Handlers[key.Instance].Activated()
assert(clicks == 1, "click not delivered")
props.Badge, props.Enabled = nil, false
key:Update(props)
assert(not key.Instance:FindFirstChild("Badge", true).Visible, "badge not cleared")
client.Handlers[key.Instance].Activated()
assert(clicks == 1, "a disabled key still clicks")
-- A press scales the drawn key, never the hit box, and repaints its face darker.
local face = key.Instance:FindFirstChild("Face", true):FindFirstChildWhichIsA("UIGradient")
props.Enabled = true
key:Update(props)
local idle = face.Color
client.Handlers[key.Instance].MouseButton1Down()
assert(face.Color ~= idle, "a press does not darken the face")
assert(math.abs(key.Instance.Body.PressScale.Scale - Theme.Look.PressScale) < 1e-6)
client.Handlers[key.Instance].MouseButton1Up()
assert(face.Color == idle and key.Instance.Body.PressScale.Scale == 1)
key:Destroy()

local close = UI.Button.new({ Size = "Close", OnClick = function() end })
assert(close.Instance.Size == UDim2.fromOffset(Theme.Size.Tap, Theme.Size.Tap), "close hit box under a tap")
close:Destroy()
for _, size in { "M", "L" } do
	local extent = client.Load("src/client/UI/Components/Button").Extent(size)
	assert(extent.Y >= Theme.Size.Tap, `{size} button under a tap`)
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

-- The menu shell: rows and tabs in, kit drawing out; a missing colour is refused (tests/menus.luau builds real ones).
local closed = false
local shell = UI.Shell.new({
	Name = "Settings",
	Title = "Settings",
	Icon = "Settings",
	Colour = "Blue",
	OnClose = function()
		closed = true
	end,
})
shell:Render({
	Rows = { { Name = "Music", Title = "Music", Text = "On", Icon = "Star" } },
	Tabs = {},
	OnTab = function() end,
})
local modal = shell.Gui
assert(modal.DisplayOrder == Theme.Layer.Modal and not modal.Enabled)
shell:Open()
assert(modal.Enabled)
Client.Audit(modal, Theme)
client.Tap(modal:FindFirstChild("Close", true))
assert(closed, "close key does not close")
assert(modal:FindFirstChild("Body", true):FindFirstChild("Music"), "row not in the body")
shell:Destroy()
assert(not pcall(UI.Shell.new, { Name = "X", Title = "x", Colour = "Grey", OnClose = function() end }))

print(
	"PASS ui-kit: Theme floors and icons, HUD/menu geometry on 7 profiles, Button/Display/Dock/Row/Shell built and audited"
)
return true
