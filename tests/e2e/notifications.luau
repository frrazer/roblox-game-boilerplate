--@ scenario notifications
--@ fresh
--@ devices all
-- Toasts (Screens/Notifications.luau on the kit's Toasts stack, docs/features/leaderboard-and-notifications.md) on
-- every device profile: three `/notify` toasts (the Studio chat command, sent through the real NotificationService
-- and Notify packet) stack small at the top, centred under the coin counter (under the tutorial card while it
-- shows), inside the safe area, never under the real TouchGui Jump button or thumbstick pad, the Hud keys or the
-- coin counter, with readable text; as many as the kit's Layout.Toasts capacity says, up to three.
-- Toasts last 3 s: the checks and the capture run right after the last one shows. Not yet run live: the chat
-- command is sent with TextChannel:SendAsync from the client step, which is unproven in plugin context.
--@ step Client toasts placed
do
	local TEXTS =
		{ "QA toast one", "QA toast two", "QA toast three: a longer line that wraps onto a second line" }
	local player = H.player()
	H.waitFor("ClientReady", 60, function()
		return player:GetAttribute("ClientReady")
	end)
	H.waitFor("loading screen gone", 15, function()
		return player.PlayerGui:FindFirstChild("Loading") == nil
	end)
	if H.device and H.device.touch then
		H.waitFor("touch Jump button shown", 15, H.touchJump)
	end
	local gui = player.PlayerGui
	-- The daily reward window opens by itself on boot; close it so the capture shows the toasts over the Hud.
	task.wait(1) -- the daily reward window's open tween settles
	local daily = gui:FindFirstChild("DailyReward")
	if daily and daily.Enabled then
		local close = daily:FindFirstChild("Close", true)
		if close then
			H.tap(close)
			H.waitFor("daily reward window closed", 5, function()
				return not daily.Enabled
			end)
		end
	end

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
	for index, text in TEXTS do
		H.waitFor(`toast {index} shown`, 10, function()
			for _, toast in toasts() do
				local label = toast:FindFirstChild("Label", true)
				if label and label.Text == text then
					return true
				end
			end
			return false
		end)
		task.wait(0.3) -- the stack reflows and the toast's pop settles
	end

	H.check(not sender:GetAttribute("SendError"), tostring(sender:GetAttribute("SendError")))
	sender:Destroy()

	local area = { at = screen.AbsolutePosition, size = screen.AbsoluteSize }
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

	local shown = toasts()
	local kitScale = screen:FindFirstChild("KitScale", true)
	local scale = if kitScale and kitScale:IsA("UIScale") then kitScale.Scale else 1
	-- The capacity the kit computes for this screen (tests/notifications.luau proves two fit without the card);
	-- the third toast may have pushed the first out.
	local Layout = require(player.PlayerScripts:WaitForChild("UI"):WaitForChild("Layout"))
	local fit = Layout.Fit(
		screen.AbsoluteSize,
		workspace.CurrentCamera.ViewportSize,
		game:GetService("UserInputService").TouchEnabled
	)
	local tutorial = gui:FindFirstChild("Tutorial")
	local card = tutorial and tutorial:FindFirstChild("GuideCard", true)
	local guide = card ~= nil and H.shown(card)
	local _, _, capacity = Layout.Toasts(fit, #TEXTS, guide)
	local expected = math.min(capacity, #TEXTS)
	H.check(
		#shown >= math.min(2, expected) and #shown <= expected,
		`{#shown} toasts shown, expected {math.min(2, expected)} to {expected} (guide card shown: {guide})`
	)
	for index, toast in shown do
		local middle = toast.AbsolutePosition.X + toast.AbsoluteSize.X / 2 - area.at.X
		H.check(math.abs(middle - area.size.X / 2) <= 2, `toast {index} is not centred`)
		H.check(
			toast.AbsolutePosition.Y + toast.AbsoluteSize.Y - area.at.Y <= area.size.Y * Layout.TopBand + 2,
			`toast {index} is not at the top`
		)
		if guide then
			H.check(not overlaps(toast, card), `toast {index} covers the tutorial card`)
		end
	end
	local placed = {}
	for index, toast in shown do
		local label = H.check(toast:FindFirstChild("Label", true), `toast {index} has no label`)
		H.check(inside(toast, area), `toast "{label.Text}" leaves the safe area`)
		H.check(label.TextSize * scale >= 14, `toast text renders at {label.TextSize * scale} px, under 14`)
		H.check(not toast.Active, `toast "{label.Text}" takes taps`)
		for _, control in controls do
			H.check(not overlaps(toast, control), `toast "{label.Text}" under the touch {control.Name}`)
		end
		for _, item in hudItems do
			H.check(not overlaps(toast, item), `toast "{label.Text}" over the Hud {item.Name}`)
		end
		for other = index + 1, #shown do
			H.check(not overlaps(toast, shown[other]), `toast "{label.Text}" overlaps another toast`)
		end
		table.insert(placed, {
			text = label.Text,
			at = { toast.AbsolutePosition.X, toast.AbsolutePosition.Y },
			size = { toast.AbsoluteSize.X, toast.AbsoluteSize.Y },
		})
	end
	local controlNames = {}
	for _, control in controls do
		table.insert(controlNames, control.Name)
	end
	return { device = H.device and H.device.name, toasts = placed, controls = controlNames }
end
--@ capture toasts
