--@ scenario analytics-session
--@ fresh
--@ leaves
-- TelemetryService (docs/features/analytics.md) reports a session start on join, every screen UIController opens
-- (ScreenOpened packet) and a session end with the duration and departure point when the player leaves. In
-- Studio nothing is sent: each event prints "[Analytics] ...", so the Server console is the evidence. The Hud
-- starts open on every boot, so it is the screen observed without driving the client. The last step kicks the
-- player (the real PlayerRemoving path); `--@ leaves` makes the runner stop Play afterwards.
--@ step Server session start
do
	H.player()
	H.waitFor("[Analytics] session start", 30, function()
		return string.find(H.log(), "[Analytics] session start", 1, true)
	end)
	return "session start reported"
end
--@ step Client screens opened
do
	local player = H.player()
	H.waitFor("ClientReady", 60, function()
		return player:GetAttribute("ClientReady")
	end)
	local hud = H.waitFor("Hud on screen", 15, function()
		local gui = player.PlayerGui:FindFirstChild("Hud")
		return gui and gui:IsA("ScreenGui") and gui.Enabled and gui
	end)
	return `UIController opened {hud.Name}`
end
--@ step Server screen opened
do
	H.waitFor("[Analytics] screen Hud", 15, function()
		return string.find(H.log(), "[Analytics] screen Hud", 1, true)
	end)
	return "screen Hud reported"
end
--@ step Server session end
do
	local player = H.player()
	H.check(
		not string.find(H.log(), "[Analytics] session end", 1, true),
		"session end reported before the player left"
	)
	player:Kick("analytics-session scenario: session end")
	local line = H.waitFor("[Analytics] session end", 15, function()
		return string.match(H.log(), "%[Analytics%] session end %d+ %w+ [^\n]+")
	end)
	local screen = string.match(line, "^%[Analytics%] session end %d+ (%w+)")
	H.check(screen ~= "Loading", `departure screen still Loading after screens opened: {line}`)
	return line
end
