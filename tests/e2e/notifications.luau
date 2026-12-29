--@ scenario notifications
--@ fresh
--@ devices all
-- Notifications (Screens/Notifications.luau on the kit's Toasts, docs/features/leaderboard-and-notifications.md) on
-- every device profile: three `/notify` sent together (the Studio chat command, through the real NotificationService
-- and Notify packet) follow each other, never two at a time, each small at the very top and centred, inside the safe
-- area, never under the real TouchGui Jump button or thumbstick pad, the tutorial card, the Hud keys or the coin
-- counter, with readable text. The last one lasts 3 s: the capture runs right after its checks.
--@ step Client toasts placed
do
	local TEXTS =
		{ "QA toast one", "QA toast two", "QA toast three: a longer line that wraps onto a second line" }
	local player = H.player()
	H.ready()
	local gui = player.PlayerGui
	H.closeMenus()

	local screen = H.check(gui:FindFirstChild("Notifications"), "Notifications ScreenGui missing")
	H.check(
		screen.Enabled and screen.ScreenInsets ~= Enum.ScreenInsets.None,
		"Notifications off or ignores the safe area"
	)
	-- SendAsync runs in the player's LocalScript context and may yield even when a command has been consumed.
	-- This temporary client script only sends the predefined /notify commands for this Play's player.
	local commands = game:GetService("TextChatService"):FindFirstChild("DebugCommands")
	H.check(commands and commands:FindFirstChild("notify"), "the Studio /notify command is missing")
	local sender = Instance.new("LocalScript")
	sender.Name = "QA_SendNotifications"
	sender.Source = [[
		local channel = game:GetService("TextChatService"):WaitForChild("TextChannels"):WaitForChild("RBXGeneral")
		local messages = game:GetService("HttpService"):JSONDecode(script:GetAttribute("Messages"))
		for _, text in messages do
			task.spawn(function()
				local ok, problem = pcall(channel.SendAsync, channel, "/notify " .. text)
				if not ok then script:SetAttribute("SendError", tostring(problem)) end
			end)
			task.wait(0.35)
		end
	]]
	sender:SetAttribute("Messages", game:GetService("HttpService"):JSONEncode(TEXTS))
	sender.Parent = gui
	local function toasts()
		local found = {}
		for _, object in screen:GetDescendants() do
			if object.Name == "Toast" and object:IsA("GuiObject") and H.shown(object) then
				table.insert(found, object)
			end
		end
		return found
	end
	-- The real touch controls, Hud keys and coin counter: one coordinate space (AbsolutePosition) for every ScreenGui.
	local controls = H.touchControls()
	if H.device and H.device.touch then
		H.check(#controls >= 2, `only {#controls} touch controls found on {H.device.name}`)
	end
	local hudItems = {}
	local hud = gui:FindFirstChild("Hud")
	if hud and hud.Enabled then
		for _, object in hud:GetDescendants() do
			if (object:IsA("GuiButton") or object.Name == "CashDisplay") and H.shown(object) then
				table.insert(hudItems, object)
			end
		end
	end

	local kitScale = screen:FindFirstChild("KitScale", true)
	local scale = if kitScale and kitScale:IsA("UIScale") then kitScale.Scale else 1
	local tutorial = gui:FindFirstChild("Tutorial")
	local placed = {}
	for index, text in TEXTS do
		local toast = H.waitFor(`toast {index} shown`, 10, function()
			local shown = toasts()
			H.check(#shown <= 1, `{#shown} toasts at a time`)
			local label = shown[1] and shown[1]:FindFirstChild("Label", true)
			return label and label.Text == string.upper(text) and shown[1]
		end)
		task.wait(0.4) -- it drops into place
		H.check(#toasts() == 1 and toast.Parent, `toast {index} is not alone or left at once`)
		local at, size = toast.AbsolutePosition, toast.AbsoluteSize
		local middle = at.X + size.X / 2 - screen.AbsolutePosition.X
		H.check(math.abs(middle - screen.AbsoluteSize.X / 2) <= 2, `toast {index} is not centred`)
		local above = at.Y - screen.AbsolutePosition.Y
		H.check(above <= if H.isPhone() then 12 else 32, `toast {index} is not at the top`)
		H.check(H.isPhone() or above >= 14, `toast {index} is stuck to the top edge`)
		H.check(H.inside(toast, screen), `toast {index} leaves the safe area`)
		local letters = toast:FindFirstChild("Label", true).TextSize * scale
		H.check(letters >= 14, `toast text renders at {letters} px, under 14`)
		H.check(not toast.Active, `toast {index} takes taps`)
		local card = tutorial and tutorial:FindFirstChild("GuideCard", true)
		H.check(
			not (card and H.shown(card) and H.overlaps(toast, card)),
			`toast {index} covers the tutorial card`
		)
		for _, control in controls do
			H.check(not H.overlaps(toast, control), `toast {index} under the touch {control.Name}`)
		end
		for _, item in hudItems do
			H.check(not H.overlaps(toast, item), `toast {index} over the Hud {item.Name}`)
		end
		table.insert(placed, { text = text, at = { at.X, at.Y }, size = { size.X, size.Y } })
	end
	H.check(not sender:GetAttribute("SendError"), tostring(sender:GetAttribute("SendError")))
	sender:Destroy()
	local controlNames = {}
	for _, control in controls do
		table.insert(controlNames, control.Name)
	end
	return { device = H.device and H.device.name, toasts = placed, controls = controlNames }
end
--@ capture toasts
