--!nocheck
-- Tutorial guide headless: on the four device profiles of qa/devices.json, Layout.Guide puts the card small, at
-- the very top and centred, clear of the touch controls and HUD keys, wide
-- enough for every step; Layout.Pointer puts the arrow beside each tutorial key facing it, clear of the rest; then
-- the kit Guide built into detached Lune instances.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Client = require("../../lib/client")
local client = Client.new()
local Theme, Layout, UI = client.Theme, client.Layout, client.UI
local UDim2, Vector2 = roblox.UDim2, roblox.Vector2

local Tutorial = require("../../../src/shared/Features/Tutorial/Config")
local profiles = serde.decode("json", fs.readFile("qa/devices.json")).profiles
assert(#profiles == 4, "qa/devices.json no longer has four profiles: update Client.Devices")

local placements = {}
-- The Hud keys the tutorial points at.
local TARGETS = {
	Shop = assert(table.find(client.HudKeys, "Shop")),
	Inventory = assert(table.find(client.HudKeys, "Inventory")),
}
local function inside(fit, at, size)
	return at.X >= 0 and at.Y >= 0 and at.X + size.X <= fit.Area.X and at.Y + size.Y <= fit.Area.Y
end
for _, profile in profiles do
	local size = assert(Client.Devices[profile.key], `no size for device {profile.key}`)
	-- The guide reaches the screen's top edge; the HUD starts under Roblox's bar.
	local fit = Layout.Fit(size.menu, size.screen, profile.touch)
	local hud = Layout.Fit(size.area, size.screen, profile.touch, 0, size.bar)
	local label = profile.key
	local jumpAt = fit.Area - fit.Jump
	local stickAt, stickSize = Layout.Stick(fit)
	local keys, key = Layout.Keys(hud, #client.HudKeys)
	local ratio = hud.S / fit.S
	for index, at in keys do
		keys[index] = at * ratio + Vector2.new(0, size.bar / fit.S)
	end
	key *= ratio
	local pill = Vector2.new(Theme.Size.DisplayWidth, Theme.Size.Display)
	local counter = Layout.Top(hud, pill) * ratio + Vector2.new(0, size.bar / fit.S)
	pill *= ratio
	local touch = {}
	if profile.touch then
		touch = {
			{ At = jumpAt, Size = fit.Jump, Name = "Jump button" },
			{ At = stickAt, Size = stickSize, Name = "thumbstick" },
		}
	end

	-- The card: inside the safe area, clear of the touch controls, the HUD keys and the counter, and wide enough
	-- for the longest title and hint beside the icon.
	local cardAt, card = Layout.Guide(fit)
	assert(inside(fit, cardAt, card), `{label}: card leaves the safe area`)
	assert(card.Y == Theme.Size.Guide and card.X <= Theme.Size.Toast.X, `{label}: card is not small`)
	-- Top, centred: its centre on the screen's centre line.
	assert(cardAt.Y + card.Y <= fit.Area.Y / 4, `{label}: card is not in the top band`)
	assert(math.abs(cardAt.X + card.X / 2 - fit.Area.X / 2) <= 1, `{label}: card is not centred`)
	for _, control in touch do
		assert(
			not Layout.Overlaps(cardAt, card, control.At, control.Size),
			`{label}: card under the {control.Name}`
		)
	end
	for index, at in keys do
		assert(not Layout.Overlaps(cardAt, card, at, key), `{label}: card over HUD key {index}`)
	end
	assert(not Layout.Overlaps(cardAt, card, counter, pill), `{label}: card over the coin counter`)
	local room = card.X - Theme.Size.NoticeBlock - Theme.Space.S - Theme.Space.S
	for _, step in Tutorial.Steps do
		-- The font averages under 0.55 em per character.
		for _, line in
			{
				{ step.Title, Theme.Text.Key },
				{ step.Text, Theme.Text.Small },
				{ step.TouchText or "", Theme.Text.Small },
			}
		do
			local width = #line[1] * line[2] * 0.55
			assert(width <= room, `{label}: "{line[1]}" ({width} px) does not fit the card ({room} px)`)
		end
	end
	assert(Theme.Text.Small * fit.S >= Theme.Text.Floor, `{label}: card text under the floor`)

	-- The pointer at each tutorial key: inside the area, clear of the other keys, the counter, the card and the
	-- touch controls.
	for name, index in TARGETS do
		local avoid = { { At = counter, Size = pill }, { At = cardAt, Size = card } }
		for other, at in keys do
			if other ~= index then
				table.insert(avoid, { At = at, Size = key })
			end
		end
		local side = Vector2.new(Theme.Size.Pointer, Theme.Size.Pointer)
		local spot, angle = Layout.Pointer(fit, { At = keys[index], Size = key }, avoid)
		local where = `{label}: pointer at {name} ({angle} deg)`
		local reach = Vector2.new(fit.Inset / 2, 0)
		assert(
			inside(fit, spot + reach, side) or inside(fit, spot - reach, side),
			`{where} leaves the safe area`
		)
		assert(angle ~= 45, `{where} hides its key`)
		for _, rect in avoid do
			assert(not Layout.Overlaps(spot, side, rect.At, rect.Size), `{where} over something it avoids`)
		end
		for _, control in touch do
			assert(
				not Layout.Overlaps(spot, side, control.At, control.Size),
				`{where} under the {control.Name}`
			)
		end
		-- Beside the key, pointing at it: the arrow's tip side faces the key's centre.
		local middle, aim = keys[index] + key / 2, spot + side / 2
		local facing = ({
			[0] = middle.X > aim.X,
			[180] = middle.X < aim.X,
			[90] = middle.Y > aim.Y,
			[-90] = middle.Y < aim.Y,
			[45] = middle.X > aim.X and middle.Y > aim.Y,
		})[angle]
		assert(facing, `{where} does not face the key`)
		if angle == 45 then
			-- Boxed in: on the key itself, never past its edges.
			assert(
				spot.X >= keys[index].X
					and spot.Y >= keys[index].Y
					and spot.X + side.X <= keys[index].X + key.X
					and spot.Y + side.Y <= keys[index].Y + key.Y,
				`{where} leaves its key`
			)
		end
		placements[angle] = true
	end
end
assert(placements[0], "the pointer sits left of a key somewhere")
-- Boxed in on every side: on the key's own top-left corner, pointing in.
do
	local fit = Layout.Fit(Client.Devices.pc.area, Client.Devices.pc.screen, false)
	local wall = { { At = Vector2.zero, Size = Vector2.new(fit.Area.X, 300) } }
	local spot, angle = Layout.Pointer(fit, { At = Vector2.new(400, 100), Size = Theme.Size.Key }, wall)
	assert(angle == 45 and spot == Vector2.new(400, 100), "boxed-in fallback")
end

-- The kit Guide in detached instances on a phone fit: the card where Layout.Guide puts it, Kit tags, Theme text
-- roles, never taking taps; the pointer beside its target, hidden without one.
local phone = Client.Devices.phone
client.MenuFit = Layout.Fit(phone.menu, phone.screen, true)
local root = UI.Mount("Tutorial", Theme.Layer.Toast)
local guide = UI.Guide.new({ Root = root })
local card = guide.Instance:FindFirstChild("GuideCard")
local pointer = guide.Instance:FindFirstChild("GuidePointer")
assert(guide.Instance.Parent == root.Frame and card and pointer, "guide built on the screen root")
assert(not card.Visible and not pointer.Visible, "nothing shows before Show or Point")
guide:Show({ Icon = "Inventory", Title = "Equip your Pup", Text = "Items, then Equip" })
local cardAt, cardSize = Layout.Guide(client.MenuFit)
assert(
	card.Visible and card.Position == UDim2.fromOffset(cardAt.X, cardAt.Y),
	"card where Layout.Guide puts it"
)
assert(card.Size == UDim2.fromOffset(cardSize.X, cardSize.Y))
assert(
	card:FindFirstChild("Title", true).Text == "EQUIP YOUR PUP"
		and card:FindFirstChild("Text", true).Text == "ITEMS, THEN EQUIP"
)
assert(card:FindFirstChild("Icon", true).Image == Theme.Icon.Inventory)
Client.Audit(guide.Instance, Theme)
for _, object in guide.Instance:GetDescendants() do
	assert(not object:IsA("GuiButton"), `{object:GetFullName()}: the guide never takes taps`)
end
assert(card.Active == false and pointer.Active == false, "the guide swallows taps")
-- Lune instances have no layout: a stand-in key and screen origin in rendered px.
root.Gui = { AbsolutePosition = Vector2.zero }
local s = client.MenuFit.S
local phoneKeys, phoneKey = Layout.Keys(client.MenuFit, #client.HudKeys)
local keyAt = phoneKeys[TARGETS.Inventory]
local target = { AbsolutePosition = keyAt * s, AbsoluteSize = phoneKey * s }
guide:Point(target :: any)
assert(pointer.Visible, "pointer shown at its target")
local expected = Layout.Pointer(
	client.MenuFit,
	{ At = keyAt, Size = phoneKey },
	{ { At = cardAt, Size = cardSize } }
)
local placed = pointer.Position
assert(
	math.abs(placed.X.Offset - expected.X) < 1e-3 and math.abs(placed.Y.Offset - expected.Y) < 1e-3,
	"pointer where Layout.Pointer puts it"
)
guide:Show(nil)
assert(not card.Visible and pointer.Visible, "the card hides on its own")
guide:Point(nil)
assert(not pointer.Visible, "no target, no pointer")
guide:Destroy()
assert(guide.Instance.Parent == nil, "Destroy leaves the guide behind")
root:Destroy()

print(
	"PASS tutorial-guide: card small, top and centred; card and pointer clear of the touch controls, HUD keys and counter on 4 devices; kit Guide"
)
return true
