--@ scenario hud
--@ fresh
--@ devices all
-- The phone-first HUD (Screens/Hud.luau, docs/design-system.md "The main menu") on every device profile: the coin
-- counter (top right, level with Roblox's own buttons) and the named keys (the tutorial arrow and the other scenarios find them by name) in Dock order down the
-- right edge (on a phone against both top corners), each a thumb target inside the safe area and clear of the touch controls, the Shop key's news dot,
-- then a clean capture with no menu open (the Rewards menu opens by itself on boot and is closed like a player would).
-- Not yet run live.
--@ step Client hud keys
do
	local gui = H.ready()
	local hud = H.waitFor("Hud on screen", 15, function()
		local found = gui:FindFirstChild("Hud")
		return found and found:IsA("ScreenGui") and found.Enabled and found
	end)
	H.closeMenus()

	H.check(hud.ScreenInsets ~= Enum.ScreenInsets.None, "Hud ignores the safe area")
	local controls = H.touchControls()

	-- Dock order, top first: Config/Menus order, less the menus no page fills. Keys wrap into columns on short screens,
	-- so order is checked as reading order: a later key is lower in the same column, or in a column further from the
	-- edge it hugs, or on the next line. On a phone the second half hugs the left edge, no key sits in the middle third
	-- of the width, and the first line stays in the upper 40% of the screen, out of the thumbs' way.
	local order = string.split(hud:GetAttribute("DockKeys"), ",")
	local last = 0
	for _, name in order do
		for index, menu in require(H.ReplicatedStorage.Config.Menus) do
			if `{menu.Name}Button` == name then
				H.check(index > last, `{name} is out of Config/Menus order`)
				last = index
			end
		end
	end
	H.check(last > 0, "no Hud key is in Config/Menus")
	local found = {}
	local previous = nil
	for _, name in order do
		local key = H.check(hud:FindFirstChild(name, true), `Hud key {name} missing`)
		H.check(key:IsA("GuiButton") and H.shown(key), `{name} not shown`)
		local size = key.AbsoluteSize
		H.checkKey(key, hud)
		local middle = (key.AbsolutePosition.X + size.X / 2 - hud.AbsolutePosition.X) / hud.AbsoluteSize.X
		if H.isPhone() then
			H.check(middle < 1 / 3 or middle > 2 / 3, `{name} sits in the middle of the phone screen`)
		end
		if previous then
			local a, b = previous.AbsolutePosition, key.AbsolutePosition
			local half = hud.AbsolutePosition.X + hud.AbsoluteSize.X / 2
			local inward = if b.X < half and a.X < half then b.X > a.X + 1 else b.X < a.X - 1
			H.check(
				b.Y >= a.Y + previous.AbsoluteSize.Y or inward,
				`{name} is out of Dock order after {previous.Name}`
			)
		end
		previous = key
		table.insert(found, { name, size.X, size.Y })
	end
	local shopKey = hud:FindFirstChild("ShopButton", true)
	if shopKey then
		local dot = shopKey:FindFirstChild("Badge", true)
		H.check(dot and H.shown(dot), "Shop key has no news dot before the shop is opened")
	end
	local cash = H.check(hud:FindFirstChild("CashDisplay", true), "coin counter missing")
	H.check(
		H.shown(cash) and H.inside(cash, gui.Notifications, if H.isPhone() then 16 else 0),
		"coin counter not shown inside the safe area"
	)
	for _, control in controls do
		H.check(not H.overlaps(cash, control), `coin counter under the touch {control.Name}`)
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
