-- Prepended to every scenario step by scripts/studio-test.mjs (not a scenario), followed by the scenario's own
-- tests/e2e/<Feature>/_harness.luau when there is one. Runs in plugin context inside
-- the step's datamodel; game modules required here are fresh copies, so only require pure config/rules.
local H = {}
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
H.Players, H.RunService, H.ReplicatedStorage = Players, RunService, ReplicatedStorage

function H.check(condition, message)
	if not condition then
		error(message, 2)
	end
	return condition
end

function H.waitFor(label, timeout, fn)
	local started = os.clock()
	local last
	while os.clock() - started < timeout do
		local ok, value = pcall(fn)
		if ok and value then
			return value
		end
		last = value
		task.wait(0.1)
	end
	error(`timeout after {timeout}s: {label} (last: {tostring(last)})`, 2)
end

-- True when the GuiObject and every GuiObject ancestor are Visible.
function H.shown(object)
	while object and object:IsA("GuiObject") do
		if not object.Visible then
			return false
		end
		object = object.Parent
	end
	return true
end

function H.isClient()
	return Players.LocalPlayer ~= nil
end

function H.player()
	if H.isClient() then
		return Players.LocalPlayer
	end
	return H.waitFor("a player", 30, function()
		return Players:GetPlayers()[1]
	end)
end

function H.character()
	local player = H.player()
	return H.waitFor("character", 30, function()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		return humanoid and humanoid.Health > 0 and character:FindFirstChild("HumanoidRootPart") and character
	end)
end

-- Every console line of this datamodel so far, joined with newlines.
function H.log()
	local text = {}
	for _, entry in game:GetService("LogService"):GetLogHistory() do
		table.insert(text, entry.message)
	end
	return table.concat(text, "\n")
end

-- A feature's pure shared module: H.feature("Shop", "Config").
function H.feature(name, module)
	return require(ReplicatedStorage.Features[name][module])
end

-- Client: hold the camera at a CFrame for captures. Never change CameraType: Studio's assistant resets it after
-- every execute_luau. A render step after the camera scripts overrides the CFrame instead.
function H.holdCamera(cframe)
	RunService:UnbindFromRenderStep("QA_Camera")
	RunService:BindToRenderStep("QA_Camera", Enum.RenderPriority.Camera.Value + 1, function()
		workspace.CurrentCamera.CFrame = cframe
	end)
	task.wait()
end

function H.releaseCamera()
	RunService:UnbindFromRenderStep("QA_Camera")
end

-- The run's device profile under `--@ device`/`--@ devices` (qa/devices.json plus the resolved preset):
-- { profile, label, name, width?, height?, viewport, touch, notch }. The runner sets it after this file; nil otherwise.
H.device = nil :: any

-- Client: the touch controls' Jump button once Roblox's TouchGui shows it, or nil.
function H.touchJump()
	local touchGui = H.player().PlayerGui:FindFirstChild("TouchGui")
	local jump = touchGui and touchGui:FindFirstChild("JumpButton", true)
	return jump and touchGui.Enabled and H.shown(jump) and jump or nil
end

-- Client: the touch controls shown on screen now (Jump button and thumbstick), for overlap checks; empty
-- without touch. The dynamic thumbstick counts as its drawn pad (the union of its shown images), not its input
-- frame (40% x 2/3 of the screen): phone HUD keys sit above the pad, inside that frame (docs/design-system.md).
-- Each entry has Name, AbsolutePosition and AbsoluteSize.
function H.touchControls()
	local controls = {}
	local touchGui = H.player().PlayerGui:FindFirstChild("TouchGui")
	if touchGui and touchGui.Enabled then
		for _, name in { "JumpButton", "DynamicThumbstickFrame", "ThumbstickFrame" } do
			local control = touchGui:FindFirstChild(name, true)
			if control and control:IsA("GuiObject") and H.shown(control) then
				if name ~= "DynamicThumbstickFrame" then
					table.insert(controls, control)
					continue
				end
				local low, high = nil, nil
				for _, image in control:GetDescendants() do
					if image:IsA("ImageLabel") and H.shown(image) and image.ImageTransparency < 1 then
						local at, size = image.AbsolutePosition, image.AbsoluteSize
						low = if low then low:Min(at) else at
						high = if high then high:Max(at + size) else at + size
					end
				end
				if low and high then
					table.insert(controls, { Name = name, AbsolutePosition = low, AbsoluteSize = high - low })
				end
			end
		end
	end
	return controls
end

-- Client: a tap where a player's finger or mouse would land: the centre of the GuiObject, in screen pixels.
function H.tap(button)
	local origin = Instance.new("ScreenGui")
	origin.ScreenInsets = Enum.ScreenInsets.None
	origin.Parent = H.player().PlayerGui
	task.wait()
	local center = button.AbsolutePosition + button.AbsoluteSize / 2 - origin.AbsolutePosition
	origin:Destroy()
	local input =
		H.check(game:GetService("UserInputService"):CreateVirtualInput(), "virtual input unavailable")
	input:SendMousePosition(center)
	input:SendMouseButton(center, Enum.UserInputType.MouseButton1, true, 0)
	task.wait(0.05)
	input:SendMouseButton(center, Enum.UserInputType.MouseButton1, false, 0)
end

function H.checkRewardToast(menu, prefix)
	local notifications = H.player().PlayerGui.Notifications
	local panel = menu:FindFirstChild("Panel", true)
	H.waitFor("visible reward notification", 3, function()
		for _, toast in notifications:GetDescendants() do
			if toast.Name == "Toast" and H.shown(toast) then
				local label = toast:FindFirstChild("Label", true)
				if label and string.find(label.Text, string.upper(prefix), 1, true) then
					return true
				end
			end
		end
		return false
	end)
	for _, toast in notifications:GetDescendants() do
		if toast.Name == "Toast" and H.shown(toast) then
			-- On the menu's header (Layout.Toasts): never over the cards or the player's coins.
			local body = H.check(panel:FindFirstChild("Body", true), "the menu has no body")
			H.check(not H.overlaps(toast, body), "reward toast covers the menu's cards")
			local coins = menu:FindFirstChild("BalanceDisplay", true)
			H.check(not coins or not H.overlaps(toast, coins), "reward toast covers the coins")
			for _, control in H.touchControls() do
				local a, b = toast.AbsolutePosition, control.AbsolutePosition
				local s, t = toast.AbsoluteSize, control.AbsoluteSize
				H.check(
					a.X >= b.X + t.X or b.X >= a.X + s.X or a.Y >= b.Y + t.Y or b.Y >= a.Y + s.Y,
					"reward toast overlaps " .. control.Name
				)
			end
		end
	end
end

-- Boxes on screen: a GuiObject, a ScreenGui (its safe area) or any { AbsolutePosition, AbsoluteSize }.
function H.overlaps(a, b)
	local p, s, q, t = a.AbsolutePosition, a.AbsoluteSize, b.AbsolutePosition, b.AbsoluteSize
	return p.X < q.X + t.X and q.X < p.X + s.X and p.Y < q.Y + t.Y and q.Y < p.Y + s.Y
end

-- `side`: how far past the box's sides it may go (none by default).
function H.inside(object, box, side)
	local reach = (side or 0) + 0.5
	local at, size, low, room =
		object.AbsolutePosition, object.AbsoluteSize, box.AbsolutePosition, box.AbsoluteSize
	return at.X >= low.X - reach
		and at.Y >= low.Y - 0.5
		and at.X + size.X <= low.X + room.X + reach
		and at.Y + size.Y <= low.Y + room.Y + 0.5
end

-- A key a thumb can use: 44 px or more both ways, inside `box`, clear of the touch controls. A phone's
-- HUD keys may take the inner half of the inset beside it: they are above the notch (Layout.Keys).
function H.checkKey(key, box)
	local size = key.AbsoluteSize
	H.check(size.X >= 44 and size.Y >= 44, `{key.Name} is {size.X} x {size.Y} px, under a thumb target`)
	local inset = game:GetService("GuiService"):GetInsetArea(Enum.ScreenInsets.None).Width
		- box.AbsoluteSize.X
	H.check(H.inside(key, box, if H.isPhone() then inset / 4 else 0), `{key.Name} leaves {box.Name}`)
	for _, control in H.touchControls() do
		H.check(not H.overlaps(key, control), `{key.Name} under the touch {control.Name}`)
	end
end

function H.isPhone()
	return H.device ~= nil and (H.device.profile == "phone" or H.device.profile == "android")
end

-- Client: the game booted and playable. Returns the PlayerGui.
function H.ready()
	local player = H.player()
	H.waitFor("ClientReady", 60, function()
		return player:GetAttribute("ClientReady")
	end)
	H.waitFor("loading screen gone", 15, function()
		return player.PlayerGui:FindFirstChild("Loading") == nil
	end)
	return player.PlayerGui
end

function H.closeMenu(name)
	local menu = H.player().PlayerGui[name]
	H.tap(H.check(menu:FindFirstChild("Close", true), `{name} has no Close key`))
	H.waitFor(`{name} closed`, 5, function()
		return not menu.Enabled
	end)
end

-- Closes the menu that opens by itself on boot (a daily reward waiting), as a player would: the touch controls, put
-- aside by an open menu, are back.
function H.closeMenus()
	task.wait(1) -- its open tween settles
	local gui = H.player().PlayerGui
	for _, spec in require(ReplicatedStorage.Config.Menus) do
		local menu = gui:FindFirstChild(spec.Name)
		if menu and menu.Enabled then
			H.closeMenu(spec.Name)
		end
	end
	if H.device and H.device.touch then
		H.waitFor("touch Jump button shown", 15, H.touchJump)
	end
end

-- Taps a menu's tab key.
function H.openTab(menu, tab)
	H.tap(H.check(menu:FindFirstChild(`Tab_{tab}`, true), `{menu.Name} has no {tab} tab`))
	task.wait(0.3)
end

-- Opens a menu with its Hud key, then a tab. Returns its ScreenGui.
function H.openMenu(name, tab)
	local gui = H.player().PlayerGui
	H.tap(H.check(gui.Hud:FindFirstChild(`{name}Button`, true), `Hud {name}Button missing`))
	local menu = H.waitFor(`{name} open`, 10, function()
		local found = gui:FindFirstChild(name)
		return found and found.Enabled and found
	end)
	task.wait(0.5) -- the Shell's open pop settles
	if tab then
		H.openTab(menu, tab)
	end
	return menu
end

-- The card or row `name` of an open menu, turning its pages from the first until it shows. nil when it is on none.
function H.item(menu, name)
	local function turn(key)
		local button = menu:FindFirstChild(key, true)
		if not (button and H.shown(button) and button.Active) then
			return false
		end
		H.tap(button)
		task.wait(0.2)
		return true
	end
	while turn("Previous") do
	end
	repeat
		local found = menu:FindFirstChild("Body", true):FindFirstChild(name)
		if found then
			return found
		end
	until not turn("Next")
	return nil
end

-- An open menu holds on this device, page after page: the whole safe area taken, every key usable by a thumb, every
-- text whole, nothing over anything else. Returns the panel and the names of what was on it; leaves the first page.
function H.checkMenu(menu)
	H.check(menu.ScreenInsets ~= Enum.ScreenInsets.None, `{menu.Name} ignores the safe area`)
	local panel = H.check(menu:FindFirstChild("Panel", true), `{menu.Name} has no kit Shell panel`)
	H.check(H.inside(panel, menu), `{menu.Name} panel leaves the safe area`)
	H.check(panel.AbsoluteSize.Y >= menu.AbsoluteSize.Y - 2, `{menu.Name} is not full height`)
	H.check(H.touchJump() == nil, `Roblox's touch controls show over {menu.Name}`)
	H.check(panel:FindFirstChild("Close", true), `{menu.Name} has no Close key`)
	local body = panel:FindFirstChild("Body", true)
	local names = {}
	local function page()
		for _, object in panel:GetDescendants() do
			if not (object:IsA("GuiObject") and H.shown(object)) then
				continue
			end
			H.check(not object:IsA("ScrollingFrame"), `{menu.Name} scrolls`)
			if object:IsA("GuiButton") then
				H.checkKey(object, panel)
				table.insert(names, object.Name)
			elseif object:IsA("TextLabel") and object.Text ~= "" then
				H.check(object.TextFits, `{menu.Name}: "{object.Text}" is cut off ({object:GetFullName()})`)
			end
		end
		local items = body:GetChildren()
		for index, item in items do
			if item:IsA("GuiObject") and H.shown(item) then
				H.check(H.inside(item, body), `{menu.Name}: {item.Name} leaves the menu's body`)
				for other = index + 1, #items do
					local next = items[other]
					if next:IsA("GuiObject") and H.shown(next) then
						H.check(not H.overlaps(item, next), `{menu.Name}: {item.Name} overlaps {next.Name}`)
					end
				end
			end
		end
	end
	page()
	local turned = 0
	while true do
		local key = panel:FindFirstChild("Next", true)
		if not (key and H.shown(key) and key.Active) then
			break
		end
		H.tap(key)
		task.wait(0.2)
		turned += 1
		page()
	end
	for _ = 1, turned do
		H.tap(panel:FindFirstChild("Previous", true))
		task.wait(0.2)
	end
	return panel, names
end

-- Verify departure in the server that is closing. Studio can destroy both play datamodels before MCP replies.
function H.expectDeparture()
	H.check(
		not string.find(H.log(), "[Analytics] session end", 1, true),
		"session ended before the player left"
	)
	local tag = "QADEPART|" .. game:GetService("HttpService"):GenerateGUID(false) .. "|"
	game:BindToClose(function()
		local ok, value = pcall(function()
			local line = H.waitFor("analytics session end", 12, function()
				return string.match(H.log(), "%[Analytics%] session end %d+ %w+ [^\n]+")
			end)
			H.check(not string.find(line, " Loading ", 1, true), `departure screen still Loading: {line}`)
			return line
		end)
		print(tag .. game:GetService("HttpService"):JSONEncode({ ok = ok, value = tostring(value) }))
	end)
	return { departureTag = tag }
end

-- Client: the device safe-area insets in pixels (left, top, right, bottom), from a full-screen ScreenGui and a
-- DeviceSafeInsets one. All zero on a screen without a notch or home indicator.
function H.safeInsets()
	local gui = H.player().PlayerGui
	local function rect(insets)
		local screen = Instance.new("ScreenGui")
		screen.Name = "QA_Insets"
		screen.IgnoreGuiInset = true
		screen.ScreenInsets = insets
		screen.Parent = gui
		task.wait()
		task.wait()
		local position, size = screen.AbsolutePosition, screen.AbsoluteSize
		screen:Destroy()
		return position, size
	end
	local fullAt, fullSize = rect(Enum.ScreenInsets.None)
	local safeAt, safeSize = rect(Enum.ScreenInsets.DeviceSafeInsets)
	local left, top = safeAt.X - fullAt.X, safeAt.Y - fullAt.Y
	return {
		left = left,
		top = top,
		right = (fullAt.X + fullSize.X) - (safeAt.X + safeSize.X),
		bottom = (fullAt.Y + fullSize.Y) - (safeAt.Y + safeSize.Y),
	}
end
