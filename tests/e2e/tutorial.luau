--@ scenario tutorial
--@ fresh
--@ devices all
-- The first-minute tutorial (docs/features/tutorial.md) played end to end as a fresh player on every device, with
-- player inputs only: the character walks with Humanoid:Move in a render step right after the PlayerModule's, as a
-- stick or WASD does (never placed or teleported), and every key is tapped where a finger lands (H.tap). Each step's
-- card and arrow are checked on the device (inside the safe area, clear of the touch controls and the HUD keys,
-- text over the floor) and captured: move, coin (with its gold beam), pet (arrow at Items), pet-menu (arrow at the
-- Equip key inside Items), shop (arrow at the Shop key). The server's TutorialStep attribute must follow each
-- input, the funnel steps reach the analytics module in order and the finish pays once. A Studio place that kept
-- data from an earlier Play starts over with the Studio-only /reset. Not yet run live.
--@ step Server fresh player
do
	local player = H.player()
	H.waitFor("player data loaded (leaderstats)", 30, function()
		return player:FindFirstChild("leaderstats")
	end)
	local step = H.waitFor("TutorialStep attribute", 15, function()
		local value = player:GetAttribute("TutorialStep")
		return type(value) == "string" and value
	end)
	return `TutorialStep {step} on join`
end
--@ step Client move card
do
	local player = H.player()
	local gui = player.PlayerGui
	H.waitFor("ClientReady", 60, function()
		return player:GetAttribute("ClientReady")
	end)
	H.waitFor("loading screen gone", 15, function()
		return gui:FindFirstChild("Loading") == nil
	end)
	if H.device and H.device.touch then
		H.waitFor("touch Jump button shown", 15, H.touchJump)
	end
	local reset = false
	if player:GetAttribute("TutorialStep") ~= "Move" then
		-- This Studio place kept data from an earlier Play: start over as a fresh player would.
		local channel = H.waitFor("chat channel", 15, function()
			local channels = game:GetService("TextChatService"):FindFirstChild("TextChannels")
			return channels and channels:FindFirstChild("RBXGeneral")
		end)
		local ok, problem = pcall(channel.SendAsync, channel, "/reset")
		H.check(ok, `could not send /reset: {tostring(problem)}`)
		H.waitFor("TutorialStep back to Move after /reset", 10, function()
			return player:GetAttribute("TutorialStep") == "Move"
		end)
		reset = true
	end
	task.wait(1) -- the daily reward window's open tween settles
	-- The daily reward window opens by itself on a fresh join and covers the Hud: close it first, as a player would.
	local daily = gui:FindFirstChild("DailyReward")
	if daily and daily.Enabled then
		H.tap(H.check(daily:FindFirstChild("Close", true), "daily reward window has no Close key"))
		H.waitFor("daily reward window closed", 5, function()
			return not daily.Enabled
		end)
	end

	local screen = H.check(gui:FindFirstChild("Tutorial"), "no Tutorial screen")
	H.check(
		screen.Enabled and screen.ScreenInsets ~= Enum.ScreenInsets.None,
		"Tutorial off or ignores the safe area"
	)
	local card = H.waitFor("tutorial card shown", 10, function()
		local found = screen:FindFirstChild("GuideCard", true)
		return found and H.shown(found) and found
	end)
	local area = { at = screen.AbsolutePosition, size = screen.AbsoluteSize }
	local function inside(object)
		local at, size = object.AbsolutePosition, object.AbsoluteSize
		return at.X >= area.at.X - 0.5
			and at.Y >= area.at.Y - 0.5
			and at.X + size.X <= area.at.X + area.size.X + 0.5
			and at.Y + size.Y <= area.at.Y + area.size.Y + 0.5
	end
	local function overlaps(a, b)
		local p, s, q, t = a.AbsolutePosition, a.AbsoluteSize, b.AbsolutePosition, b.AbsoluteSize
		return p.X < q.X + t.X and q.X < p.X + s.X and p.Y < q.Y + t.Y and q.Y < p.Y + s.Y
	end
	H.check(inside(card), "the card leaves the safe area")
	-- Small, at the top and centred (Layout.Guide): under the coin counter, in the top band, on the centre line.
	local cardMiddle = card.AbsolutePosition.X + card.AbsoluteSize.X / 2 - area.at.X
	H.check(math.abs(cardMiddle - area.size.X / 2) <= 2, "the card is not centred")
	H.check(
		card.AbsolutePosition.Y + card.AbsoluteSize.Y - area.at.Y <= area.size.Y * 0.65 + 2,
		"the card is not at the top"
	)
	H.check(card.AbsoluteSize.X <= area.size.X * 0.6, "the card is not small")
	for _, control in H.touchControls() do
		H.check(not overlaps(card, control), `the card is under the touch {control.Name}`)
	end
	for _, object in gui.Hud.KitRoot:GetChildren() do
		if object:IsA("GuiObject") and H.shown(object) then
			H.check(not overlaps(card, object), `the card covers the Hud {object.Name}`)
		end
	end
	local title = card:FindFirstChild("Title", true)
	local hint = card:FindFirstChild("Text", true)
	local tutorial = H.config("Tutorial")
	local first = tutorial.Steps[1]
	local touch = game:GetService("UserInputService").TouchEnabled
	H.check(title.Text == first.Title, `card title "{title.Text}"`)
	H.check(
		hint.Text == (if touch and first.TouchText then first.TouchText else first.Text),
		`card hint "{hint.Text}"`
	)
	for _, label in { title, hint } do
		H.check(label.TextFits, `"{label.Text}" does not fit the card`)
		local rendered = label.TextBounds.Y
		H.check(rendered >= 14, `"{label.Text}" renders {rendered} px tall, under the 14 px floor`)
	end
	task.wait(0.4) -- the card's pop settles before the capture
	return { device = H.device and H.device.name, reset = reset, title = title.Text, hint = hint.Text }
end
--@ capture tutorial-move
--@ step Client walk
do
	local player = H.player()
	local character = H.character()
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local start = root.Position
	-- Away from the coins (they sit at z = -14), so this walk finishes Move and nothing else.
	local direction = Vector3.new(0, 0, 1)
	local RunService = game:GetService("RunService")
	RunService:BindToRenderStep("QA_TutorialWalk", Enum.RenderPriority.Input.Value + 1, function()
		humanoid:Move(direction, false)
	end)
	local ok, problem = pcall(H.waitFor, "TutorialStep FirstCoin after walking", 10, function()
		return player:GetAttribute("TutorialStep") == "FirstCoin"
	end)
	RunService:UnbindFromRenderStep("QA_TutorialWalk")
	humanoid:Move(Vector3.zero, false)
	H.check(ok, tostring(problem))
	local walked = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(start.X, 0, start.Z)).Magnitude
	H.check(walked >= H.config("Tutorial").MoveDistance, `Move finished after only {walked} studs`)
	local screen = player.PlayerGui.Tutorial
	H.waitFor("coin card", 5, function()
		local title = screen:FindFirstChild("Title", true)
		return title and title.Text == "Grab a coin" and H.shown(title)
	end)
	local beam = H.waitFor("gold beam to a coin", 5, function()
		local found = root:FindFirstChild("TutorialBeam")
		local target = found and found.Attachment1
		return target and target.Parent and target.Parent:HasTag("Coin") and found
	end)
	task.wait(0.6) -- the character stops and the card's pop settles
	return { walked = walked, beamTo = beam.Attachment1.Parent.Name }
end
--@ capture tutorial-coin
--@ step Client collect a coin
do
	local player = H.player()
	local character = H.character()
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local cash = player.leaderstats:FindFirstChildWhichIsA("ValueBase")
	local before = cash and cash.Value
	local coin = root.TutorialBeam.Attachment1.Parent
	local direction = Vector3.zero
	local RunService = game:GetService("RunService")
	RunService:BindToRenderStep("QA_TutorialWalk", Enum.RenderPriority.Input.Value + 1, function()
		humanoid:Move(direction, false)
	end)
	-- Walk where the beam leads, steering like a stick, until the server counts the coin.
	local ok, problem = pcall(H.waitFor, "TutorialStep EquipPet after the coin", 15, function()
		local offset = Vector3.new(coin.Position.X - root.Position.X, 0, coin.Position.Z - root.Position.Z)
		direction = if offset.Magnitude > 0.2 then offset.Unit else Vector3.zero
		return player:GetAttribute("TutorialStep") == "EquipPet"
	end)
	direction = Vector3.zero
	RunService:UnbindFromRenderStep("QA_TutorialWalk")
	humanoid:Move(Vector3.zero, false)
	H.check(ok, tostring(problem))
	if cash then
		H.waitFor("the coin counted", 5, function()
			return cash.Value > before
		end)
	end
	H.waitFor("the beam goes once the coin step is done", 5, function()
		return root:FindFirstChild("TutorialBeam") == nil
	end)

	local gui = player.PlayerGui
	local screen = gui.Tutorial
	local pointer = H.waitFor("arrow at the Items key", 5, function()
		local title = screen:FindFirstChild("Title", true)
		local found = screen:FindFirstChild("GuidePointer", true)
		return title and title.Text == "Equip your Pup" and found and H.shown(found) and found
	end)
	local key = H.check(gui.Hud:FindFirstChild("InventoryButton", true), "Hud InventoryButton missing")
	task.wait(0.4) -- the arrow's pop settles
	local function overlaps(a, b)
		local p, s, q, t = a.AbsolutePosition, a.AbsoluteSize, b.AbsolutePosition, b.AbsoluteSize
		return p.X < q.X + t.X and q.X < p.X + s.X and p.Y < q.Y + t.Y and q.Y < p.Y + s.Y
	end
	local function near(a, b)
		local reach = a.AbsoluteSize.Magnitude / 2 + b.AbsoluteSize.Magnitude / 2 + 20
		return ((a.AbsolutePosition + a.AbsoluteSize / 2) - (b.AbsolutePosition + b.AbsoluteSize / 2)).Magnitude
			<= reach
	end
	H.check(near(pointer, key), "the arrow is not beside the Items key")
	for _, control in H.touchControls() do
		H.check(not overlaps(pointer, control), `the arrow is under the touch {control.Name}`)
	end
	for _, object in gui.Hud.KitRoot:GetChildren() do
		if object ~= key and object:IsA("GuiObject") and H.shown(object) then
			H.check(not overlaps(pointer, object), `the arrow covers the Hud {object.Name}`)
		end
	end
	H.check(not overlaps(pointer, screen:FindFirstChild("GuideCard", true)), "the arrow covers the card")
	return { coin = coin.Name, pets = player:GetAttribute("EquippedPets") }
end
--@ capture tutorial-pet
--@ step Client open Items
do
	local gui = H.player().PlayerGui
	H.tap(gui.Hud:FindFirstChild("InventoryButton", true))
	local menu = H.waitFor("Inventory open", 10, function()
		local found = gui:FindFirstChild("Inventory")
		return found and found.Enabled and found
	end)
	local function equipKey()
		for _, object in menu:GetDescendants() do
			if object:IsA("GuiButton") and object.Name == "Action" and H.shown(object) then
				local label = object:FindFirstChild("Label", true)
				if label and label.Text == "Equip" then
					return object
				end
			end
		end
		return nil
	end
	local key = H.waitFor("an Equip key for the given Pup", 10, equipKey)
	local screen = gui.Tutorial
	local pointer = screen:FindFirstChild("GuidePointer", true)
	H.waitFor("the card steps aside for the menu", 5, function()
		return not H.shown(screen:FindFirstChild("GuideCard", true))
	end)
	H.reveal(key)
	task.wait(0.6) -- the Shell's open pop and the arrow's move settle
	H.check(H.shown(pointer), "no arrow inside Items")
	local reach = key.AbsoluteSize.Magnitude / 2 + pointer.AbsoluteSize.Magnitude / 2 + 20
	local gap = (key.AbsolutePosition + key.AbsoluteSize / 2)
		- (pointer.AbsolutePosition + pointer.AbsoluteSize / 2)
	H.check(gap.Magnitude <= reach, "the arrow is not beside the Equip key")
	return { row = key.Parent and key.Parent.Name }
end
--@ capture tutorial-pet-menu
--@ step Client equip the Pup
do
	local player = H.player()
	local gui = player.PlayerGui
	local menu = gui.Inventory
	local before = player:GetAttribute("EquippedPets")
	local cash = player.leaderstats:FindFirstChildWhichIsA("ValueBase")
	local coins = cash and cash.Value
	local key
	for _, object in menu:GetDescendants() do
		if object:IsA("GuiButton") and object.Name == "Action" and H.shown(object) then
			local label = object:FindFirstChild("Label", true)
			if label and label.Text == "Equip" then
				key = object
				break
			end
		end
	end
	H.tap(H.check(key, "the Equip key went away"))
	H.waitFor("TutorialStep OpenedShop after equipping", 10, function()
		return player:GetAttribute("TutorialStep") == "OpenedShop"
	end)
	local after = player:GetAttribute("EquippedPets")
	if cash then
		-- EquipPet is the last server-observed step: the reward goes out here, never on the client's shop report.
		H.waitFor("the reward paid at the last server-observed step", 5, function()
			return cash.Value - coins == H.config("Tutorial").Reward
		end)
	end
	H.tap(H.check(menu:FindFirstChild("Close", true), "Inventory has no Close key"))
	H.waitFor("Inventory closed", 5, function()
		return not menu.Enabled
	end)
	local screen = gui.Tutorial
	local pointer = H.waitFor("card and arrow for the shop", 5, function()
		local card = screen:FindFirstChild("GuideCard", true)
		local title = card and card:FindFirstChild("Title", true)
		local found = screen:FindFirstChild("GuidePointer", true)
		return title
			and title.Text == "Open the Shop"
			and H.shown(card)
			and found
			and H.shown(found)
			and found
	end)
	task.wait(0.4)
	local key = gui.Hud:FindFirstChild("ShopButton", true)
	local reach = key.AbsoluteSize.Magnitude / 2 + pointer.AbsoluteSize.Magnitude / 2 + 20
	local gap = (key.AbsolutePosition + key.AbsoluteSize / 2)
		- (pointer.AbsolutePosition + pointer.AbsoluteSize / 2)
	H.check(gap.Magnitude <= reach, "the arrow is not beside the Shop key")
	return { before = before, after = after }
end
--@ capture tutorial-shop
--@ step Client open the shop
do
	local player = H.player()
	local gui = player.PlayerGui
	local cash = player.leaderstats:FindFirstChildWhichIsA("ValueBase")
	local before = cash and cash.Value
	H.tap(gui.Hud:FindFirstChild("ShopButton", true))
	H.waitFor("TutorialStep Done after opening the shop", 10, function()
		return player:GetAttribute("TutorialStep") == "Done"
	end)
	local screen = gui.Tutorial
	H.waitFor("the guide is gone", 5, function()
		return not H.shown(screen:FindFirstChild("GuideCard", true))
			and not H.shown(screen:FindFirstChild("GuidePointer", true))
	end)
	if cash then
		task.wait(0.5)
		H.check(cash.Value == before, "the client-reported shop step paid coins")
	end
	local shop = H.waitFor("Shop open", 5, function()
		local found = gui:FindFirstChild("Shop")
		return found and found.Enabled and found
	end)
	H.tap(H.check(shop:FindFirstChild("Close", true), "Shop has no Close key"))
	H.waitFor("Shop closed", 5, function()
		return not shop.Enabled
	end)
	return "tutorial done, guide hidden, no coins for the shop step"
end
--@ step Server funnel
do
	local lines = {
		"[Analytics] onboarding 5 Moved",
		"[Analytics] onboarding 2 FirstCoin",
		"[Analytics] onboarding 6 EquippedPet",
		`[Analytics] economy Source {H.config("Tutorial").Reward} Onboarding Tutorial`,
		"[Analytics] onboarding 3 OpenedShop",
		"[Analytics] onboarding 7 TutorialDone",
	}
	local log = H.waitFor("TutorialDone reached the analytics module", 10, function()
		local text = H.log()
		return string.find(text, lines[#lines], 1, true) and text
	end)
	local from = 1
	for _, line in lines do
		local at = string.find(log, line, from, true)
		H.check(at, `"{line}" missing or out of order`)
		from = at + #line
	end
	return "funnel Moved, FirstCoin, EquippedPet, OpenedShop, TutorialDone in order; reward logged once"
end
