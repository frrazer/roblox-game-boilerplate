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
	task.wait(1) -- let opening tweens (a daily reward waiting) settle before the capture
	return { hud = hud.Name, cash = cash.Text }
end
--@ step Client device
do
	-- Touch profiles show Roblox's touch controls; the notched phone has a non-zero safe-area inset.
	H.closeMenus() -- a daily reward waiting opens over the main menu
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
		-- inside the Hud's safe area (a phone's may reach beside it, above the notch) and clear of the touch Jump button and
		-- thumbstick. Rectangles are AbsolutePosition/AbsoluteSize, one coordinate space for every ScreenGui.
		local gui = H.player().PlayerGui
		local hud = gui:FindFirstChild("Hud")
		H.check(hud.ScreenInsets ~= Enum.ScreenInsets.None, "Hud ignores the safe area")
		local controls = H.touchControls()
		local keys = {}
		for _, object in hud:GetDescendants() do
			if object:IsA("GuiButton") and H.shown(object) then
				H.checkKey(object, hud)
				table.insert(keys, object.Name)
			end
		end
		-- Every Dock key the Hud lists (DockKeys: one per menu this game has) is shown.
		local listed = hud:GetAttribute("DockKeys")
		H.check(type(listed) == "string", "Hud has no DockKeys attribute")
		local expected = if listed == "" then 0 else #string.split(listed, ",")
		H.check(#keys >= expected, `only {#keys} of {expected} menu keys shown`)
		local cash = hud:FindFirstChild("CashDisplay", true)
		H.check(
			cash and H.inside(cash, hud.Parent.Notifications, if H.isPhone() then 16 else 0),
			"coin counter leaves the safe area"
		)
		for _, control in controls do
			H.check(not H.overlaps(cash, control), `coin counter under the touch {control.Name}`)
		end
		local controlNames = {}
		for _, control in controls do
			table.insert(controlNames, control.Name)
		end
		menu = {
			keys = keys,
			controls = controlNames,
			area = { hud.AbsoluteSize.X, hud.AbsoluteSize.Y },
		}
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
