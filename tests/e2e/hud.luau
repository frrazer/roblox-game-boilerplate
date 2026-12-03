--@ scenario hud
--@ fresh
--@ devices all
-- The phone-first HUD (Screens/Hud.luau, docs/design-system.md "The main menu") on every device profile: the coin
-- counter and the named keys (the tutorial arrow and the other scenarios find them by name) in Dock order down the
-- right edge, each a thumb target inside the safe area and clear of the touch controls, the Shop key's SALE badge,
-- then a clean capture with no menu open. The daily reward window opens by itself on boot; its Close key is tapped
-- like a player would (VirtualInputManager) before the capture. Not yet run live.
--@ step Client hud keys
do
	local player = H.player()
	H.waitFor("ClientReady", 60, function()
		return player:GetAttribute("ClientReady")
	end)
	H.waitFor("loading screen gone", 15, function()
		return player.PlayerGui:FindFirstChild("Loading") == nil
	end)
	local gui = player.PlayerGui
	local hud = H.waitFor("Hud on screen", 15, function()
		local found = gui:FindFirstChild("Hud")
		return found and found:IsA("ScreenGui") and found.Enabled and found
	end)
	if H.device and H.device.touch then
		H.waitFor("touch Jump button shown", 15, H.touchJump)
	end
	task.wait(1) -- the daily reward window's open tween and the touch controls settle

	local daily = gui:FindFirstChild("DailyReward")
	if daily and daily.Enabled then
		local close = H.check(daily:FindFirstChild("Close", true), "daily reward window has no Close key")
		H.tap(close)
		H.waitFor("daily reward window closed", 5, function()
			return not daily.Enabled
		end)
	end

	H.check(hud.ScreenInsets ~= Enum.ScreenInsets.None, "Hud ignores the safe area")
	local area = { at = hud.AbsolutePosition, size = hud.AbsoluteSize }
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
	local controls = H.touchControls()
	local phone = H.device and (H.device.profile == "phone" or H.device.profile == "android")

	-- Dock order, top first (Hud.luau KEYS after the playtime gift). Keys wrap into columns on short screens, so
	-- order is checked as reading order: a later key is lower in the same column, or in a column further from the
	-- edge it hugs (further left on the right edge; on a phone the second half hugs the left edge, further right).
	-- On a phone no key sits in the middle third of the screen's width.
	-- Each removable feature's key sits in its marked block (tools/features/features.json).
	local order = {
		-- feature: shop
		"ShopButton",
		-- end feature: shop
		-- feature: inventory
		"InventoryButton",
		-- end feature: inventory
		-- feature: daily
		"DailyButton",
		-- end feature: daily
		-- feature: rewards
		"RewardsButton",
		-- end feature: rewards
		-- feature: settings
		"SettingsButton",
		-- end feature: settings
	}
	H.check(
		hud:GetAttribute("DockKeys") == table.concat(order, ","),
		`Hud DockKeys {hud:GetAttribute("DockKeys")} differ from the expected keys`
	)
	local found = {}
	local previous = nil
	for _, name in order do
		local key = H.check(hud:FindFirstChild(name, true), `Hud key {name} missing`)
		H.check(key:IsA("GuiButton") and H.shown(key), `{name} not shown`)
		local size = key.AbsoluteSize
		H.check(size.X >= 44 and size.Y >= 44, `{name} is {size.X} x {size.Y} px, under a thumb target`)
		H.check(inside(key), `{name} leaves the safe area`)
		for _, control in controls do
			H.check(not overlaps(key, control), `{name} under the touch {control.Name}`)
		end
		local middle = (key.AbsolutePosition.X + size.X / 2 - area.at.X) / area.size.X
		if phone then
			H.check(middle < 1 / 3 or middle > 2 / 3, `{name} sits in the middle of the phone screen`)
		end
		if previous then
			local a, b = previous.AbsolutePosition, key.AbsolutePosition
			local half = area.at.X + area.size.X / 2
			local inward = if b.X < half and a.X < half then b.X > a.X + 1 else b.X < a.X - 1
			H.check(
				(math.abs(a.X - b.X) < 1 and b.Y > a.Y) or inward,
				`{name} is out of Dock order after {previous.Name}`
			)
		end
		previous = key
		table.insert(found, { name, size.X, size.Y })
	end
	-- feature: playtime
	local gift = hud:FindFirstChild("GiftButton", true)
	H.check(gift and gift:IsA("GuiButton"), "Hud GiftButton missing")
	if H.shown(gift) then
		H.check(inside(gift), "GiftButton leaves the safe area")
	end
	-- end feature: playtime
	-- feature: shop
	local sale = false
	for _, label in hud:FindFirstChild("ShopButton", true):GetDescendants() do
		if label:IsA("TextLabel") and label.Text == "SALE" and H.shown(label) then
			sale = true
		end
	end
	H.check(sale, "Shop key has no SALE badge before the shop is opened")
	-- end feature: shop
	local cash = H.check(hud:FindFirstChild("CashDisplay", true), "coin counter missing")
	H.check(H.shown(cash) and inside(cash), "coin counter not shown inside the safe area")
	for _, control in controls do
		H.check(not overlaps(cash, control), `coin counter under the touch {control.Name}`)
	end
	for _, name in { "Shop", "Inventory", "DailyReward", "Rewards", "Settings" } do
		local modal = gui:FindFirstChild(name)
		H.check(not (modal and modal:IsA("ScreenGui") and modal.Enabled), `{name} still open over the HUD`)
	end
	local viewport = workspace.CurrentCamera.ViewportSize
	return {
		device = H.device and H.device.name,
		viewport = { viewport.X, viewport.Y },
		keys = found,
		cash = hud:FindFirstChild("Cash", true).Text,
	}
end
--@ capture hud
