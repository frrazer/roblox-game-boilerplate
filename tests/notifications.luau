--!nocheck
-- Notifications (toasts) headless: Layout.Toasts on the four device profiles of qa/devices.json keeps every
-- toast inside the safe area, clear of the touch Jump button, the thumbstick's input frame, the HUD key grid and
-- the coin counter, with readable text; then the kit's Toasts stack built into detached Lune instances (stacking
-- newest at the bottom, dropping the oldest past its capacity, reflowing when one goes).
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

-- The four device profiles (qa/devices.json keys, phone first): safe area and full screen in rendered px.
local SIZES = {
	phone = { area = Vector2.new(750, 311), screen = Vector2.new(844, 390) },
	android = { area = Vector2.new(640, 324), screen = Vector2.new(640, 360) },
	tablet = { area = Vector2.new(1024, 714), screen = Vector2.new(1024, 768) },
	pc = { area = Vector2.new(1920, 1022), screen = Vector2.new(1920, 1080) },
}
local profiles = serde.decode("json", fs.readFile("qa/devices.json")).profiles
assert(#profiles == 4, "qa/devices.json no longer has four profiles: update SIZES")

local HUD_KEYS = 6 -- Screens/Hud.luau: playtime gift + Shop, Inventory, Daily, Rewards, Settings
local MAX = 4 -- Screens/Notifications.luau
local least = {}
for _, profile in profiles do
	local size = assert(SIZES[profile.key], `no size for device {profile.key}`)
	local fit = Layout.Fit(size.area, size.screen, profile.touch)
	local positions, toast, capacity = Layout.Toasts(fit, MAX)
	local label = profile.key
	assert(
		capacity >= 1 and #positions == math.min(MAX, capacity),
		`{label}: {#positions} of capacity {capacity}`
	)
	least[label] = capacity
	-- Readable: two lines of Small text fit the face, and the text renders over the floor.
	assert(
		toast.Y - 2 * Theme.Look.Line >= 2 * Theme.Text.Small,
		`{label}: toast face too short for two lines`
	)
	assert(Theme.Text.Small * fit.S >= Theme.Text.Floor, `{label}: toast text under the floor`)
	assert(toast.X >= Theme.Size.Tap * 4, `{label}: toast only {toast.X} design px wide`)
	local jumpAt = fit.Area - fit.Jump
	local thumbAt, thumbSize = Layout.Thumb(fit)
	local keys = Layout.Keys(fit, HUD_KEYS)
	local pill = Vector2.new(Theme.Size.DisplayWidth, Theme.Size.Display)
	local counter = Layout.Top(fit, pill, keys)
	for index, at in positions do
		local name = `{label} toast {index}`
		assert(
			at.X >= 0 and at.Y >= 0 and at.X + toast.X <= fit.Area.X and at.Y + toast.Y <= fit.Area.Y,
			`{name} leaves the safe area`
		)
		if profile.touch then
			assert(not Layout.Overlaps(at, toast, jumpAt, fit.Jump), `{name} under the Jump button`)
			assert(not Layout.Overlaps(at, toast, thumbAt, thumbSize), `{name} under the thumbstick`)
		end
		for keyIndex, key in keys do
			assert(not Layout.Overlaps(at, toast, key, Theme.Size.Key), `{name} over HUD key {keyIndex}`)
		end
		assert(not Layout.Overlaps(at, toast, counter, pill), `{name} over the coin counter`)
		for other = index + 1, #positions do
			assert(not Layout.Overlaps(at, toast, positions[other], toast), `{name} overlaps toast {other}`)
		end
		if index > 1 then
			assert(at.Y > positions[index - 1].Y, `{name}: the newest toast is not the lowest`)
		end
	end
	-- Fewer toasts than the capacity take the lowest slots, centred the same way.
	local one = Layout.Toasts(fit, 1)
	assert(#one == 1 and one[1] == positions[#positions], `{label}: a single toast is not in the bottom slot`)
	assert(#Layout.Toasts(fit, 0) == 0, `{label}: zero toasts placed`)
end
assert(least.phone >= 2 and least.android >= 2, "phones show at least two toasts at once")
assert(least.pc >= MAX and least.tablet >= MAX, "tablet and pc show every toast")

-- The kit stack in detached instances: on a phone fit, newest at the bottom, the oldest dropped past capacity.
local phone = SIZES.phone
fitNow = Layout.Fit(phone.area, phone.screen, true)
local gui = roblox.Instance.new("ScreenGui")
local root = UI.Mount(gui, Theme.Layer.Toast)
assert(
	gui.DisplayOrder == Theme.Layer.Toast and gui.ScreenInsets == roblox.Enum.ScreenInsets.CoreUISafeInsets
)
local toasts = UI.Toasts.new({ Root = root, Max = MAX })
local first = toasts:Show("First")
assert(first.Instance.Parent ~= nil and first.Instance:GetAttribute("Kit") == "Toast")
assert(first.Instance.Active == false, "a toast swallows taps")
local text = first.Instance:FindFirstChild("Label", true)
assert(text and text.Text == "First" and text.TextWrapped and not text.TextScaled, "toast label")
assert(
	text.TextSize == Theme.Text.Small and text.FontFace.Family == Theme.Font.Body.Family,
	"toast text role"
)
for _, object in first.Instance:GetDescendants() do
	if object:IsA("GuiObject") then
		assert(object:GetAttribute("Kit"), `{object:GetFullName()} has no Kit tag`)
	end
end
local slots, size, capacity = Layout.Toasts(fitNow, MAX)
assert(first.Instance.Size == UDim2.fromOffset(size.X, size.Y), "toast size from Layout.Toasts")
assert(
	first.Instance.Position == UDim2.fromOffset(slots[#slots].X, slots[#slots].Y),
	"first toast not lowest"
)
local second = toasts:Show("Second")
local third = toasts:Show("Third")
assert(capacity == 2, `phone capacity {capacity}`)
assert(first.Instance.Parent == nil, "the oldest toast is not dropped past the capacity")
local two = Layout.Toasts(fitNow, 2)
assert(second.Instance.Position == UDim2.fromOffset(two[1].X, two[1].Y), "second toast not moved up")
assert(third.Instance.Position == UDim2.fromOffset(two[2].X, two[2].Y), "newest toast not at the bottom")
first:Destroy() -- already dropped: a second Destroy is harmless
third:Destroy()
assert(second.Instance.Position == UDim2.fromOffset(two[2].X, two[2].Y), "the stack does not reflow")
local latest = toasts:Show("New reward")
toasts:SetMax(1)
assert(
	second.Instance.Parent == nil and latest.Instance.Parent ~= nil,
	"opening a menu keeps the latest toast"
)
local panelAt, panelSize = Layout.Panel(fitNow)
assert(panelAt.Y + panelSize.Y < slots[#slots].Y, "menu overlaps its feedback slot")
toasts:SetMax(MAX)
local nextToast = toasts:Show("Next")
assert(
	latest.Instance.Parent ~= nil and nextToast.Instance.Parent ~= nil,
	"closing a menu restores the stack"
)
toasts:Destroy()
assert(latest.Instance.Parent == nil and nextToast.Instance.Parent == nil, "Destroy leaves toasts behind")
root:Destroy()

print("PASS notifications: toasts clear of the touch controls, HUD keys and counter on 4 devices; kit stack")
return true
