--!nocheck
-- Notifications (toasts) headless: Layout.Toasts on the four device profiles of qa/devices.json puts every toast at the
-- very top and centred, level with Roblox's own buttons, clear of the touch controls, the HUD keys and the coin
-- counter, with readable text, and under the tutorial card while one shows; then the kit's Toasts stack built into
-- detached Lune instances (as wide as its words, coloured by kind, newest lowest, dropping the oldest past its capacity,
-- reflowing when one goes, moving under a shown guide card).
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Client = require("./lib/client")
local client = Client.new()
local Theme, Layout, UI = client.Theme, client.Layout, client.UI
local UDim2, Vector2 = roblox.UDim2, roblox.Vector2

local profiles = serde.decode("json", fs.readFile("qa/devices.json")).profiles
assert(#profiles == 4, "qa/devices.json no longer has four profiles: update Client.Devices")

local MAX = 3 -- Screens/Notifications.luau
local least = {}
for _, profile in profiles do
	local size = assert(Client.Devices[profile.key], `no size for device {profile.key}`)
	-- Notifications reach the screen's top edge; the HUD starts under Roblox's bar, `drop` lower.
	local fit = Layout.Fit(size.menu, size.screen, profile.touch)
	local hud = Layout.Fit(size.area, size.screen, profile.touch, 0, size.bar)
	local function rendered(at)
		return (at * hud.S + Vector2.new(0, size.bar)) / fit.S
	end
	local positions, toast, capacity = Layout.Toasts(fit, MAX)
	local label = profile.key
	assert(
		capacity >= 1 and #positions == math.min(MAX, capacity),
		`{label}: {#positions} of capacity {capacity}`
	)
	least[label] = capacity
	-- Readable: two lines of Small text fit the face, and the text renders over the floor.
	assert(toast.Y >= 2 * Theme.Text.Small * 1.21 * 0.85, `{label}: toast face too short for two lines`)
	assert(Theme.Text.Small * fit.S >= Theme.Text.Floor, `{label}: toast text under the floor`)
	assert(toast.X >= Theme.Size.Tap * 4, `{label}: toast only {toast.X} design px wide`)
	assert(toast.X <= Theme.Size.Toast.X, `{label}: toast is not small`)
	local jumpAt = fit.Area - fit.Jump
	local stickAt, stickSize = Layout.Stick(fit)
	local keys, keySize = Layout.Keys(hud, #client.HudKeys)
	local pill = Vector2.new(Theme.Size.DisplayWidth, Theme.Size.Display)
	local counter = rendered(Layout.Top(hud, pill))
	pill, keySize = pill * hud.S / fit.S, keySize * hud.S / fit.S
	for index, key in keys do
		keys[index] = rendered(key)
	end
	for index, at in positions do
		local name = `{label} toast {index}`
		assert(
			at.X >= 0 and at.Y >= 0 and at.X + toast.X <= fit.Area.X and at.Y + toast.Y <= fit.Area.Y,
			`{name} leaves the safe area`
		)
		-- Top, centred: never near the middle of the screen, its centre on the screen's centre line.
		assert(at.Y + toast.Y <= fit.Area.Y * Layout.TopBand, `{name} is not in the top band`)
		assert(math.abs(at.X + toast.X / 2 - fit.Area.X / 2) <= 1, `{name} is not centred`)
		if profile.touch then
			assert(not Layout.Overlaps(at, toast, jumpAt, fit.Jump), `{name} under the Jump button`)
			assert(not Layout.Overlaps(at, toast, stickAt, stickSize), `{name} over the thumbstick`)
		end
		for keyIndex, key in keys do
			assert(not Layout.Overlaps(at, toast, key, keySize), `{name} over HUD key {keyIndex}`)
		end
		assert(not Layout.Overlaps(at, toast, counter, pill), `{name} over the coin counter`)
		for other = index + 1, #positions do
			assert(not Layout.Overlaps(at, toast, positions[other], toast), `{name} overlaps toast {other}`)
		end
		if index > 1 then
			assert(at.Y > positions[index - 1].Y, `{name}: the newest toast is not the lowest`)
		end
	end
	-- Fewer toasts than the capacity take the top slots, centred the same way.
	local one = Layout.Toasts(fit, 1)
	assert(#one == 1 and one[1] == positions[1], `{label}: a single toast is not in the top slot`)
	assert(one[1].Y * fit.S <= 12, `{label}: the first toast is not at the top edge`)
	-- Over a menu: one toast on the header, clear of the cards and of the player's coins.
	local overAt, over, overMax = Layout.Toasts(fit, 1, false, true)
	local window = Layout.Window(fit, true)
	assert(overMax == 1 and overAt[1].Y + over.Y <= window.Body.At.Y, `{label}: toast over the cards`)
	assert(
		overAt[1].X >= 0
			and overAt[1].X + over.X
				<= fit.Area.X - Theme.Menu.Side - Theme.Size.Tap - Theme.Size.DisplayWidth,
		`{label}: toast over the coins`
	)
	assert(#Layout.Toasts(fit, 0) == 0, `{label}: zero toasts placed`)
	-- While the tutorial card shows, toasts stack under it, never over it.
	local cardAt, card = Layout.Guide(fit)
	for index, at in (Layout.Toasts(fit, MAX, true)) do
		assert(not Layout.Overlaps(at, toast, cardAt, card), `{label} toast {index} over the guide card`)
		assert(at.Y > cardAt.Y, `{label} toast {index} above the guide card`)
	end
end
assert(least.phone >= 2 and least.android >= 2, "phones show at least two toasts at once")
assert(least.pc >= MAX and least.tablet >= MAX, "tablet and pc show every toast")

-- The kit stack in detached instances: on a phone fit, newest at the bottom, the oldest dropped past capacity.
local phone = Client.Devices.phone
client.MenuFit = Layout.Fit(phone.menu, phone.screen, true)
local root = UI.Mount("Notifications", Theme.Layer.Toast)
local gui = root.Gui
assert(
	gui.DisplayOrder == Theme.Layer.Toast and gui.ScreenInsets == roblox.Enum.ScreenInsets.DeviceSafeInsets
)
local toasts = UI.Toasts.new({ Root = root, Max = MAX })
local first = toasts:Show("First")
assert(first.Instance.Parent ~= nil and first.Instance:GetAttribute("Kit") == "Toast")
assert(first.Instance.Active == false, "a toast swallows taps")
local text = first.Instance:FindFirstChild("Label", true)
assert(text and text.Text == "FIRST" and text.TextWrapped and not text.TextScaled, "toast label")
assert(text.TextSize == Theme.Text.Key and text.FontFace.Family == Theme.Font.Body.Family, "toast text role")
Client.Audit(first.Instance, Theme)
local slots, size, capacity = Layout.Toasts(client.MenuFit, MAX)
assert(first.Instance.Size == UDim2.fromOffset(size.X, size.Y), "toast size from Layout.Toasts")
assert(first.Instance.Position == UDim2.fromOffset(slots[1].X, slots[1].Y), "first toast not in the top slot")
local body = first.Instance.Body
assert(
	body.Size.X.Offset < size.X and body.Size.X.Offset >= Theme.Size.NoticeBlock,
	"a short toast is not short"
)
local block = body.Block
assert(block.Left.Image == Theme.Art.Blue.Image, "news is not blue")
local second = toasts:Show("Second", "Reward")
assert(second.Instance.Body.Block.Left.Image == Theme.Art.Green.Image, "a reward is not green")
assert(second.Instance:FindFirstChild("Icon", true).Image == Theme.Icon.Coins, "a reward has no coins")
local third = toasts:Show("Third")
assert(capacity == 2, `phone capacity {capacity}`)
assert(first.Instance.Parent == nil, "the oldest toast is not dropped past the capacity")
local two = Layout.Toasts(client.MenuFit, 2)
assert(second.Instance.Position == UDim2.fromOffset(two[1].X, two[1].Y), "second toast not moved up")
assert(third.Instance.Position == UDim2.fromOffset(two[2].X, two[2].Y), "newest toast not at the bottom")
first:Destroy() -- already dropped: a second Destroy is harmless
third:Destroy()
assert(second.Instance.Position == UDim2.fromOffset(two[1].X, two[1].Y), "the stack does not reflow")
local latest = toasts:Show("New reward")
toasts:SetMenu(true)
assert(
	second.Instance.Parent == nil and latest.Instance.Parent ~= nil,
	"opening a menu keeps the latest toast"
)
local over = Layout.Toasts(client.MenuFit, 1, false, true)
assert(latest.Instance.Position == UDim2.fromOffset(over[1].X, over[1].Y), "toast not on the menu's header")
toasts:SetMenu(false)
-- A shown guide card pushes the stack under it, and lets it back up when it goes.
local guideRoot = UI.Mount("Tutorial", Theme.Layer.Toast)
local guide = UI.Guide.new({ Root = guideRoot })
guide:Show({ Icon = "Star", Title = "Move", Text = "Drag the stick" })
local under = Layout.Toasts(client.MenuFit, 1, true)
assert(
	latest.Instance.Position == UDim2.fromOffset(under[1].X, under[1].Y),
	"toast not moved under the guide card"
)
guide:Show(nil)
assert(latest.Instance.Position == UDim2.fromOffset(slots[1].X, slots[1].Y), "toast not back in the top slot")
guide:Destroy()
guideRoot:Destroy()
local nextToast = toasts:Show("Next")
assert(
	latest.Instance.Parent ~= nil and nextToast.Instance.Parent ~= nil,
	"closing a menu restores the stack"
)
toasts:Destroy()
assert(latest.Instance.Parent == nil and nextToast.Instance.Parent == nil, "Destroy leaves toasts behind")
root:Destroy()

print(
	"PASS notifications: toasts small, top and centred, clear of the touch controls, HUD keys, counter and guide card on 4 devices; kit stack"
)
return true
