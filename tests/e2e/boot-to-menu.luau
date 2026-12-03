--@ scenario boot-to-menu
--@ fresh
--@ devices all
-- Clean boot to the main menu: the startup markers of docs/testing.md print on both sides, the loading screen
-- clears and the Hud is on screen, then a capture, once per device profile (qa/devices.json, phone first). The
-- runner also fails on any new console error/warning not listed in qa/console-allow.json.
--@ step Server markers
do
	local log = H.log()
	for _, marker in { "Server services ready", "[DebugService] Studio commands ready" } do
		H.check(string.find(log, marker, 1, true), `missing server marker: {marker}`)
	end
	return "server markers present"
end
--@ step Client menu
do
	local player = H.player()
	H.waitFor("ClientReady", 60, function()
		return player:GetAttribute("ClientReady")
	end)
	local log = H.waitFor("client markers", 20, function()
		local text = H.log()
		return string.find(text, "Packet round trip", 1, true) and text
	end)
	for _, marker in { "Client controllers ready", "Player data loaded", "Packet round trip" } do
		H.check(string.find(log, marker, 1, true), `missing client marker: {marker}`)
	end
	-- The loading screen destroys itself after its fade once ClientReady is set.
	H.waitFor("loading screen gone", 15, function()
		return player.PlayerGui:FindFirstChild("Loading") == nil
	end)
	if workspace:GetAttribute("StudioSound") ~= true then
		local service = game:GetService("SoundService")
		local mixer = H.check(service:FindFirstChild("StudioSilentOutput"), "Studio output mute missing")
		H.check(mixer.Volume == 0, "Studio output group is audible")
		local probe = Instance.new("Sound")
		probe.Volume = 0.75
		probe.Parent = service
		H.waitFor("new sounds use the Studio output mute", 3, function()
			return probe.SoundGroup == mixer
		end)
		H.check(probe.Volume == 0.75, "Studio mute changed a sound's own volume")
		probe:Destroy()
	end
	local hud = player.PlayerGui:FindFirstChild("Hud")
	H.check(hud and hud:IsA("ScreenGui") and hud.Enabled, "Hud ScreenGui missing or disabled")
	local cash = hud:FindFirstChild("Cash", true)
	H.check(cash and H.shown(cash), "Hud coin counter not shown")
	task.wait(1) -- let opening tweens (daily reward window) settle before the capture
	return { hud = hud.Name, cash = cash.Text }
end
--@ step Client device
do
	-- Touch profiles show Roblox's touch controls; the notched phone has a non-zero safe-area inset.
	local device = H.device
	local insets = nil
	if device then
		local touchEnabled = game:GetService("UserInputService").TouchEnabled
		H.check(touchEnabled == device.touch, `TouchEnabled {touchEnabled} on {device.name}`)
		if device.touch then
			H.waitFor("touch Jump button shown", 15, H.touchJump)
		else
			H.check(H.touchJump() == nil, `touch controls shown on {device.name}`)
		end
		insets = H.safeInsets()
		if device.notch then
			local widest = math.max(insets.left, insets.top, insets.right, insets.bottom)
			H.check(widest > 0, `no safe-area inset on {device.name}`)
		end
		task.wait(0.5) -- let the touch controls settle before the checks and the capture
	end
	local menu
	do
		-- The kit main menu (src/client/UI, docs/design-system.md): every key a thumb target (>= 44 px both ways),
		-- inside the Hud's safe area (never under the notch or top bar) and clear of the touch Jump button and
		-- thumbstick. Rectangles are AbsolutePosition/AbsoluteSize, one coordinate space for every ScreenGui.
		local gui = H.player().PlayerGui
		local hud = gui:FindFirstChild("Hud")
		H.check(hud.ScreenInsets ~= Enum.ScreenInsets.None, "Hud ignores the safe area")
		local area = { at = hud.AbsolutePosition, size = hud.AbsoluteSize }
		local function inside(object, box)
			local at, size = object.AbsolutePosition, object.AbsoluteSize
			return at.X >= box.at.X - 0.5
				and at.Y >= box.at.Y - 0.5
				and at.X + size.X <= box.at.X + box.size.X + 0.5
				and at.Y + size.Y <= box.at.Y + box.size.Y + 0.5
		end
		local function overlaps(a, b)
			local p, s, q, t = a.AbsolutePosition, a.AbsoluteSize, b.AbsolutePosition, b.AbsoluteSize
			return p.X < q.X + t.X and q.X < p.X + s.X and p.Y < q.Y + t.Y and q.Y < p.Y + s.Y
		end
		local touchGui = gui:FindFirstChild("TouchGui")
		local controls = {}
		if touchGui and touchGui.Enabled then
			for _, name in { "JumpButton", "DynamicThumbstickFrame", "ThumbstickFrame" } do
				local control = touchGui:FindFirstChild(name, true)
				if control and control:IsA("GuiObject") and H.shown(control) then
					table.insert(controls, control)
				end
			end
		end
		local keys = {}
		for _, object in hud:GetDescendants() do
			if object:IsA("GuiButton") and H.shown(object) then
				local size = object.AbsoluteSize
				H.check(
					size.X >= 44 and size.Y >= 44,
					`{object.Name} is {size.X} x {size.Y} px, under a thumb target`
				)
				H.check(inside(object, area), `{object.Name} leaves the safe area`)
				for _, control in controls do
					H.check(not overlaps(object, control), `{object.Name} under the touch {control.Name}`)
				end
				table.insert(keys, object.Name)
			end
		end
		-- Every Dock key the Hud lists (DockKeys: the keys of the features this game kept) is shown.
		local listed = hud:GetAttribute("DockKeys")
		H.check(type(listed) == "string", "Hud has no DockKeys attribute")
		local expected = if listed == "" then 0 else #string.split(listed, ",")
		H.check(#keys >= expected, `only {#keys} of {expected} menu keys shown`)
		local cash = hud:FindFirstChild("CashDisplay", true)
		H.check(cash and inside(cash, area), "coin counter leaves the safe area")
		for _, control in controls do
			H.check(not overlaps(cash, control), `coin counter under the touch {control.Name}`)
		end
		local controlNames = {}
		for _, control in controls do
			table.insert(controlNames, control.Name)
		end
		menu = { keys = keys, controls = controlNames, area = { area.size.X, area.size.Y } }
	end
	local viewport = workspace.CurrentCamera.ViewportSize
	return {
		device = device and device.name,
		viewport = { viewport.X, viewport.Y },
		insets = insets,
		menu = menu,
	}
end
--@ capture menu
