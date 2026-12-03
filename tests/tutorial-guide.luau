--!nocheck
-- Tutorial guide headless: on the four device profiles of qa/devices.json, Layout.Guide puts the card small, at
-- the top and centred (under the coin counter, in the top half), clear of the touch controls and HUD keys, wide
-- enough for every step; Layout.Pointer puts the arrow beside each tutorial key facing it, clear of the rest; then
-- the kit Guide built into detached Lune instances.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local Vector2, UDim2 = roblox.Vector2, roblox.UDim2

-- A Rojo-style module tree over src/client/UI with fake engine services (as tests/ui-kit.luau does).
local paths = {}
local function walk(dir)
	paths[dir] = true
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			walk(path)
		else
			paths[path] = true
		end
	end
end
walk("src/client/UI")
local services = {
	UserInputService = { TouchEnabled = false },
	Workspace = { CurrentCamera = { ViewportSize = Vector2.new(1920, 1080) } },
	RunService = {},
	TweenService = {
		Create = function(_self, object, _info, goal)
			return {
				Play = function()
					for property, value in goal do
						object[property] = value
					end
				end,
			}
		end,
	},
}
local nodes, loaded = {}, {}
local load
local function node(path)
	if nodes[path] then
		return nodes[path]
	end
	local self = setmetatable({ __path = path }, {
		__index = function(_, key)
			if key == "Parent" then
				return node(string.match(path, "^(.*)/[^/]+$"))
			end
			local child = `{path}/{key}`
			if paths[child .. ".luau"] or paths[child] then
				return node(child)
			end
			error(`{key} is not a valid member of {path}`)
		end,
	})
	nodes[path] = self
	return self
end
local trove = "Packages/_Index/sleitnick_trove@1.8.0/trove/init.luau"
local game = {
	GetService = function(_self, name)
		if name == "ReplicatedStorage" then
			return { Packages = { Trove = { __file = trove } } }
		end
		return assert(services[name], `no fake {name}`)
	end,
}
function load(file)
	if loaded[file] == nil then
		local modulePath = string.gsub(string.gsub(file, "/init%.luau$", ""), "%.luau$", "")
		loaded[file] = luau.load(fs.readFile(file), {
			debugName = file,
			environment = {
				game = game,
				script = node(modulePath),
				Instance = roblox.Instance,
				Vector2 = Vector2,
				UDim2 = UDim2,
				UDim = roblox.UDim,
				Color3 = roblox.Color3,
				ColorSequence = roblox.ColorSequence,
				Font = roblox.Font,
				Enum = roblox.Enum,
				TweenInfo = {
					new = function(...)
						return { ... }
					end,
				},
				require = function(target)
					if type(target) == "table" and rawget(target, "__file") then
						return load(rawget(target, "__file"))
					end
					local path = rawget(target, "__path")
					return load(if paths[path .. ".luau"] then path .. ".luau" else path .. "/init.luau")
				end,
			},
		})()
	end
	return loaded[file]
end

local Theme = load("src/client/UI/Theme.luau")
local Layout = load("src/client/UI/Layout.luau")
local Primitives = load("src/client/UI/Primitives.luau")
Primitives.On = function() end
Primitives.OnChange = function() end
local fitNow
load("src/client/UI/Scale.luau").Measure = function()
	return fitNow
end
local UI = load("src/client/UI/init.luau")
local Tutorial = require("../src/shared/Config/Tutorial")

-- The four device profiles (qa/devices.json keys, phone first): safe area and full screen in rendered px.
local SIZES = {
	-- Measured by boot-to-menu on 2026-12-03 (iPhone 17 Pro, Samsung Galaxy S22 Ultra).
	phone = { area = Vector2.new(750, 324), screen = Vector2.new(874, 402) },
	android = { area = Vector2.new(678, 281), screen = Vector2.new(678, 339) },
	tablet = { area = Vector2.new(1024, 714), screen = Vector2.new(1024, 768) },
	pc = { area = Vector2.new(1920, 1022), screen = Vector2.new(1920, 1080) },
}
local profiles = serde.decode("json", fs.readFile("qa/devices.json")).profiles
assert(#profiles == 4, "qa/devices.json no longer has four profiles: update SIZES")

local HUD_KEYS = 6 -- Screens/Hud.luau: playtime gift + Shop, Inventory, Daily, Rewards, Settings
local placements = {}
local TARGETS = { Shop = 2, Inventory = 3 } -- the Hud keys the tutorial points at (Config/Tutorial Target)
local function inside(fit, at, size)
	return at.X >= 0 and at.Y >= 0 and at.X + size.X <= fit.Area.X and at.Y + size.Y <= fit.Area.Y
end
for _, profile in profiles do
	local size = assert(SIZES[profile.key], `no size for device {profile.key}`)
	local fit = Layout.Fit(size.area, size.screen, profile.touch)
	local label = profile.key
	local jumpAt = fit.Area - fit.Jump
	local stickAt, stickSize = Layout.Stick(fit)
	local keys, key = Layout.Keys(fit, HUD_KEYS)
	local pill = Vector2.new(Theme.Size.DisplayWidth, Theme.Size.Display)
	local counter = Layout.Top(fit, pill, keys, key)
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
	assert(card.Y == Theme.Size.Row and card.X <= Layout.SmallWidth, `{label}: card is not small`)
	-- Top, centred: under the counter, in the top half, its centre on the screen's centre line.
	assert(
		cardAt.Y >= counter.Y + pill.Y and cardAt.Y + card.Y <= fit.Area.Y * Layout.TopBand,
		`{label}: card is not in the top band`
	)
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
	local room = card.X - Theme.Space.M - Theme.Size.RowIcon - Theme.Space.S - Theme.Space.M
	for _, step in Tutorial.Steps do
		-- Fredoka One averages under 0.55 em per character.
		for _, line in
			{
				{ step.Title, Theme.Text.Body },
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
		local side = Vector2.new(Theme.Size.RowIcon, Theme.Size.RowIcon)
		local spot, angle = Layout.Pointer(fit, { At = keys[index], Size = key }, avoid)
		local where = `{label}: pointer at {name} ({angle} deg)`
		assert(inside(fit, spot, side), `{where} leaves the safe area`)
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
	local fit = Layout.Fit(SIZES.pc.area, SIZES.pc.screen, false)
	local wall = { { At = Vector2.zero, Size = Vector2.new(fit.Area.X, 300) } }
	local spot, angle = Layout.Pointer(fit, { At = Vector2.new(400, 100), Size = Theme.Size.Key }, wall)
	assert(angle == 45 and spot == Vector2.new(400, 100), "boxed-in fallback")
end

-- The kit Guide in detached instances on a phone fit: the card where Layout.Guide puts it, Kit tags, Theme text
-- roles, never taking taps; the pointer beside its target, hidden without one.
local phone = SIZES.phone
fitNow = Layout.Fit(phone.area, phone.screen, true)
local gui = roblox.Instance.new("ScreenGui")
local root = UI.Mount(gui, Theme.Layer.Toast)
local guide = UI.Guide.new({ Root = root })
local card = guide.Instance:FindFirstChild("GuideCard")
local pointer = guide.Instance:FindFirstChild("GuidePointer")
assert(guide.Instance.Parent == root.Frame and card and pointer, "guide built on the screen root")
assert(not card.Visible and not pointer.Visible, "nothing shows before Show or Point")
guide:Show({ Icon = "Inventory", Title = "Equip your Pup", Text = "Items, then Equip" })
local cardAt, cardSize = Layout.Guide(fitNow)
assert(
	card.Visible and card.Position == UDim2.fromOffset(cardAt.X, cardAt.Y),
	"card where Layout.Guide puts it"
)
assert(card.Size == UDim2.fromOffset(cardSize.X, cardSize.Y))
assert(
	card:FindFirstChild("Title", true).Text == "Equip your Pup"
		and card:FindFirstChild("Text", true).Text == "Items, then Equip"
)
assert(card:FindFirstChild("Icon", true).Image == Theme.Icon.Inventory)
for _, object in guide.Instance:GetDescendants() do
	if object:IsA("GuiObject") then
		assert(object:GetAttribute("Kit"), `{object:GetFullName()} has no Kit tag`)
		assert(not object:IsA("GuiButton"), `{object:GetFullName()}: the guide never takes taps`)
	end
	if object:IsA("TextLabel") then
		assert(
			not object.TextScaled and object.FontFace.Family == Theme.Font.Body.Family,
			`{object.Name} text`
		)
		assert(
			object.TextSize == Theme.Text.Body or object.TextSize == Theme.Text.Small,
			`{object.Name} role`
		)
	end
end
assert(card.Active == false and pointer.Active == false, "the guide swallows taps")
-- Lune instances have no layout: a stand-in key and screen origin in rendered px.
root.Gui = { AbsolutePosition = Vector2.zero }
local s = fitNow.S
local phoneKeys, phoneKey = Layout.Keys(fitNow, HUD_KEYS)
local keyAt = phoneKeys[3]
local target = { AbsolutePosition = keyAt * s, AbsoluteSize = phoneKey * s }
guide:Point(target :: any)
assert(pointer.Visible, "pointer shown at its target")
local expected = Layout.Pointer(fitNow, { At = keyAt, Size = phoneKey }, { { At = cardAt, Size = cardSize } })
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
