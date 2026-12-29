--!nocheck
-- Notifications headless: Layout.Toast on the four device profiles of qa/devices.json is at the very top and centred,
-- clear of the touch controls, the HUD keys and the coin counter, and over a menu on its header; then the kit's Toasts
-- built into detached Lune instances (as wide as its words, coloured by kind, one at a time), and the real screen, where
-- notifications that come together follow each other.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Client = require("./lib/client")
local client = Client.new()
local Theme, Layout, UI = client.Theme, client.Layout, client.UI
local UDim2, Vector2 = roblox.UDim2, roblox.Vector2

local profiles = serde.decode("json", fs.readFile("qa/devices.json")).profiles
assert(#profiles == 4, "qa/devices.json no longer has four profiles: update Client.Devices")

for _, profile in profiles do
	local label = profile.key
	local size = assert(Client.Devices[label], `no size for device {label}`)
	-- Notifications reach the screen's top edge; the HUD starts under Roblox's bar.
	local fit = Layout.Fit(size.menu, size.screen, profile.touch)
	local hud = Layout.Fit(size.area, size.screen, profile.touch, 0, size.bar)
	local ratio, drop = hud.S / fit.S, Vector2.new(0, size.bar / fit.S)
	local at, toast = Layout.Toast(fit)
	assert(toast.Y >= 2 * Theme.Text.Small * 1.21 * 0.95, `{label}: too short for two lines`)
	assert(Theme.Text.Small * fit.S >= Theme.Text.Floor, `{label}: text under the floor`)
	assert(toast.X >= Theme.Size.Tap * 4 and toast.X <= Theme.Size.Toast.X, `{label}: {toast.X} wide`)
	local above = at.Y * fit.S
	assert(above <= if fit.Phone then 12 else 32, `{label}: not at the top edge`)
	assert(fit.Phone or above >= 14, `{label}: stuck to the top edge`)
	assert(math.abs(at.X + toast.X / 2 - fit.Area.X / 2) <= 1, `{label}: not centred`)
	if profile.touch then
		local stickAt, stick = Layout.Stick(fit)
		assert(
			not Layout.Overlaps(at, toast, fit.Area - fit.Jump, fit.Jump),
			`{label}: under the Jump button`
		)
		assert(not Layout.Overlaps(at, toast, stickAt, stick), `{label}: over the thumbstick`)
	end
	local keys, key = Layout.Keys(hud, #client.HudKeys)
	for index, place in keys do
		assert(
			not Layout.Overlaps(at, toast, place * ratio + drop, key * ratio),
			`{label}: over HUD key {index}`
		)
	end
	local pill = Vector2.new(Theme.Size.DisplayWidth, Theme.Size.Display)
	assert(
		not Layout.Overlaps(at, toast, Layout.Top(hud, pill) * ratio + drop, pill * ratio),
		`{label}: over the coin counter`
	)
	-- Over a menu: on the header, clear of the cards and of the player's coins.
	local overAt, over = Layout.Toast(fit, true)
	assert(overAt.Y + over.Y <= Layout.Window(fit, true).Body.At.Y, `{label}: over the cards`)
	assert(
		overAt.X >= 0
			and overAt.X + over.X
				<= fit.Area.X - Theme.Menu.Side - Theme.Size.Tap - Theme.Size.DisplayWidth,
		`{label}: over the menu's coins`
	)
end

-- The real screen: three at once follow each other, the first ones faster.
local controller = client.Start({ Cash = 0 })
local screen = client.PlayerGui:FindFirstChild("Notifications")
local function showing()
	local found = {}
	for _, object in screen:GetDescendants() do
		if object.Name == "Toast" and object:IsA("Frame") then
			table.insert(found, object:FindFirstChild("Label", true).Text)
		end
	end
	return table.concat(found, ",")
end
-- Runs the last timer set, as if its time had come; returns how long it was.
local function wait()
	local timer = table.remove(client.Delayed)
	table.clear(client.Delayed)
	timer.Callback()
	return timer.Seconds
end
table.clear(client.Delayed)
for _, word in { "One", "Two", "Three" } do
	controller:Notify(word)
end
assert(showing() == "ONE", `{showing()} shown`)
assert(wait() < 2, "the first does not hurry")
wait() -- it is gone
assert(showing() == "TWO", `{showing()} after the first`)
assert(wait() < 2, "the second does not hurry")
wait()
assert(showing() == "THREE" and wait() == 3, "the last one does not stay")
wait()
assert(showing() == "", "one stays behind")
for index = 1, 9 do
	controller:Notify(`Many {index}`)
end
local seen = 0
while showing() ~= "" do
	seen += 1
	wait()
	wait()
end
assert(seen == 4, `{seen} shown out of nine at once`)

-- The kit's notification in detached instances, on a phone.
local phone = Client.Devices.phone
client.MenuFit = Layout.Fit(phone.menu, phone.screen, true)
local root = UI.Mount("Kit", Theme.Layer.Toast)
assert(
	root.Gui.DisplayOrder == Theme.Layer.Toast
		and root.Gui.ScreenInsets == roblox.Enum.ScreenInsets.DeviceSafeInsets
)
local toasts = UI.Toasts.new({ Root = root })
local first = toasts:Show("First")
local text = first.Instance:FindFirstChild("Label", true)
assert(first.Instance:GetAttribute("Kit") == "Toast" and first.Instance.Active == false, "takes taps")
assert(text.Text == "FIRST" and text.TextWrapped and text.TextSize == Theme.Text.Small, "its words")
Client.Audit(first.Instance, Theme)
local at, size = Layout.Toast(client.MenuFit)
assert(first.Instance.Position == UDim2.fromOffset(at.X, at.Y), "not in its place")
assert(first.Instance.Size == UDim2.fromOffset(size.X, size.Y))
local body = first.Instance.Body
assert(
	body.Size.X.Offset < size.X and body.Size.X.Offset >= Theme.Size.NoticeBlock,
	"not as wide as its words"
)
assert(body.Block.Left.Image == Theme.Art.Blue.Image, "news is not blue")
local second = toasts:Show("Second", "Reward")
assert(first.Instance.Parent == nil and second.Instance.Parent ~= nil, "two at a time")
assert(second.Instance.Body.Block.Left.Image == Theme.Art.Green.Image, "a reward is not green")
assert(second.Instance:FindFirstChild("Icon", true).Image == Theme.Icon.Coins, "a reward has no coins")
first:Destroy() -- already gone: harmless
toasts:SetMenu(true)
local over = Layout.Toast(client.MenuFit, true)
assert(second.Instance.Position == UDim2.fromOffset(over.X, over.Y), "not on the menu's header")
toasts:Destroy()
assert(second.Instance.Parent == nil, "Destroy leaves one behind")
root:Destroy()

print(
	"PASS notifications: at the top, one at a time, clear of the touch controls, HUD keys, counter and menu cards on 4 devices; kit; those that come together follow each other"
)
return true
