--@ scenario shop
--@ fresh
--@ devices all
-- The Shop (Screens/Shop.luau on the kit Shell, docs/features/shop.md) on every device profile: opened with the Hud
-- Shop key (a tap, like a player), it shows one section per kind of offer (coin items, coin packs, game passes),
-- every key is a thumb target clear of the touch controls, the panel stays in the safe area, and the open reaches
-- the analytics module. Every Monetization id ships as a placeholder (0), so each Robux key reads "Soon" and a tap
-- only notifies: no prompt and no purchase ever happens here. Real prompts and receipts are live-only (test
-- universe, docs/release.md). Not yet run live.
--@ step Client open shop
do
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
	task.wait(1) -- the daily reward window's open tween settles
	local gui = player.PlayerGui
	-- The daily reward window opens by itself on boot and its scrim covers the Hud: close it first, as a player would.
	local daily = gui:FindFirstChild("DailyReward")
	if daily and daily.Enabled then
		H.tap(H.check(daily:FindFirstChild("Close", true), "daily reward window has no Close key"))
		H.waitFor("daily reward window closed", 5, function()
			return not daily.Enabled
		end)
	end
	H.tap(H.check(gui.Hud:FindFirstChild("ShopButton", true), "Hud ShopButton missing"))
	local shop = H.waitFor("Shop open", 10, function()
		local found = gui:FindFirstChild("Shop")
		return found and found:IsA("ScreenGui") and found.Enabled and found
	end)
	task.wait(0.5) -- the Shell's open pop settles

	local function within(object, box)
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
	H.check(shop.ScreenInsets ~= Enum.ScreenInsets.None, "Shop ignores the safe area")
	local area = { at = shop.AbsolutePosition, size = shop.AbsoluteSize }
	local panel = H.check(shop:FindFirstChild("Panel", true), "Shop has no kit Shell panel")
	H.check(within(panel, area), "Shop panel leaves the safe area")
	local body = H.check(panel:FindFirstChild("Body", true), "Shop Shell has no body")
	local bodyBox = { at = body.AbsolutePosition, size = body.AbsoluteSize }
	local controls = H.touchControls()
	for _, control in controls do
		if control.Name == "JumpButton" then
			H.check(not overlaps(panel, control), "Shop panel under the touch JumpButton")
		end
	end

	-- One section per kind of offer, then one row per offer from config.
	local sections = { "ItemsSection" }
	-- feature: robux
	table.insert(sections, "ProductsSection")
	table.insert(sections, "PassesSection")
	-- end feature: robux
	for _, name in sections do
		H.check(body:FindFirstChild(name, true), `Shop section {name} missing`)
	end
	local function key(row)
		return row:FindFirstChildWhichIsA("GuiButton", true)
	end
	local function label(row)
		local button = key(row)
		local text = button and button:FindFirstChild("Label", true)
		return text and text.Text
	end
	for _, item in H.config("ShopCatalog").Items do
		if not item.Random then
			local row = H.check(body:FindFirstChild(`Item_{item.Id}`, true), `item row {item.Id} missing`)
			H.check(key(row), `item row {item.Id} has no key`)
		end
	end
	local soon = {}
	-- feature: robux
	local monetization = H.config("Monetization")
	for kind, list in { Product = monetization.CoinPacks, Pass = monetization.GamePasses } do
		for name, offer in list do
			local row = H.check(body:FindFirstChild(`{kind}_{name}`, true), `offer row {kind}_{name} missing`)
			if offer.Id == 0 then
				H.check(label(row) == "Soon", `placeholder {kind}_{name} reads {label(row)}, not Soon`)
				table.insert(soon, `{kind}_{name}`)
			end
		end
	end
	-- end feature: robux

	-- Check each key where the player can use it, including offers below the initial viewport.
	local keys = 0
	for _, object in panel:GetDescendants() do
		if object:IsA("GuiButton") and H.shown(object) then
			H.reveal(object)
			local size = object.AbsoluteSize
			H.check(size.X >= 44 and size.Y >= 44, `{object.Name} under a thumb target`)
			H.check(within(object, area), `{object.Name} leaves the safe area`)
			if object:IsDescendantOf(body) then
				H.check(within(object, bodyBox), `{object.Name} cannot scroll inside the shop`)
			end
			for _, control in controls do
				H.check(not overlaps(object, control), `{object.Name} under the touch {control.Name}`)
			end
			keys += 1
		end
	end
	H.check(keys >= 3, `only {keys} reachable shop keys`)
	body.CanvasPosition = Vector2.zero
	task.wait()
	return { device = H.device and H.device.name, reachableKeys = keys, placeholders = soon }
end
--@ step Server shop opened
do
	-- The open went through UIController (ScreenOpened) and the Shop (ShopOpened) to TelemetryService.
	for _, line in { "[Analytics] screen Shop", "[Analytics] shop 1 Opened" } do
		H.waitFor(line, 10, function()
			return string.find(H.log(), line, 1, true)
		end)
	end
	return "screen Shop and shop funnel Opened reported"
end
--@ capture shop
-- feature: robux
--@ step Client placeholder never prompts
do
	local gui = H.player().PlayerGui
	local shop = gui.Shop
	local panel = shop:FindFirstChild("Panel", true)
	-- The first coin pack row is near the top of the body on every device; scroll it into view to be sure.
	local monetization = H.config("Monetization")
	local first, firstOrder = nil, math.huge
	for name, pack in monetization.CoinPacks do
		if pack.Id == 0 and pack.Order < firstOrder then
			first, firstOrder = name, pack.Order
		end
	end
	if not first then
		return "no placeholder coin pack: nothing to check"
	end
	local body = panel:FindFirstChild("Body", true)
	local row = H.check(body:FindFirstChild(`Product_{first}`, true), `offer row Product_{first} missing`)
	body.CanvasPosition = Vector2.new(
		0,
		math.max(0, row.AbsolutePosition.Y - body.AbsolutePosition.Y + body.CanvasPosition.Y - 20)
	)
	task.wait(0.2)
	H.tap(H.check(row:FindFirstChildWhichIsA("GuiButton", true), "coin pack row has no key"))
	H.waitFor("Coming soon notification", 5, function()
		for _, object in gui:GetDescendants() do
			if
				object:IsA("TextLabel")
				and string.find(object.Text, "Coming soon", 1, true)
				and H.shown(object)
			then
				return true
			end
		end
		return false
	end)
	H.tap(H.check(panel:FindFirstChild("Close", true), "Shop has no Close key"))
	H.waitFor("Shop closed", 5, function()
		return not shop.Enabled
	end)
	return `Product_{first} notified Coming soon, Shop closed`
end
--@ step Server no prompt
do
	-- A placeholder never reaches the server's prompt path, so nothing about a prompt is logged.
	H.check(not string.find(H.log(), "[ShopService] Prompt", 1, true), "a prompt was attempted")
	return "no prompt attempted"
end
-- end feature: robux
