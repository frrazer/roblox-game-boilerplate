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
	if not device then
		return "no device profile"
	end
	local touchEnabled = game:GetService("UserInputService").TouchEnabled
	H.check(touchEnabled == device.touch, `TouchEnabled {touchEnabled} on {device.name}`)
	if device.touch then
		H.waitFor("touch Jump button shown", 15, H.touchJump)
	else
		H.check(H.touchJump() == nil, `touch controls shown on {device.name}`)
	end
	local insets = H.safeInsets()
	if device.notch then
		local widest = math.max(insets.left, insets.top, insets.right, insets.bottom)
		H.check(widest > 0, `no safe-area inset on {device.name}`)
	end
	local viewport = workspace.CurrentCamera.ViewportSize
	task.wait(0.5) -- let the touch controls settle before the capture
	return { device = device.name, viewport = { viewport.X, viewport.Y }, insets = insets }
end
--@ capture menu
