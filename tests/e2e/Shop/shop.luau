--@ scenario shop
--@ fresh
--@ devices all
-- The Shop (Features/Shop/Page.luau, docs/features/shop.md) on every device profile: opened with the Hud Shop key, it
-- shows one row per catalog item, every key usable by a thumb, and the open reaches the analytics module. Not yet run
-- live.
--@ step Client open shop
do
	H.ready()
	H.closeMenus()
	local panel, keys = H.checkMenu(H.openMenu("Shop"))
	local body = panel:FindFirstChild("Body", true)
	H.check(body:FindFirstChild("ItemsSection", true), "Shop section ItemsSection missing")
	for _, item in H.feature("Inventory", "Catalog").Items do
		if not item.Random then
			local row = H.check(body:FindFirstChild(`Item_{item.Id}`, true), `item row {item.Id} missing`)
			H.check(row:FindFirstChildWhichIsA("GuiButton", true), `item row {item.Id} has no key`)
		end
	end
	return { device = H.device and H.device.name, keys = keys }
end
--@ step Server shop opened
do
	-- The open went through UIController (ScreenOpened) and the Shop (ShopOpened) to TelemetryService.
	for _, line in { "[Analytics] screen Shop", "[Analytics] funnel Shop 1 Opened" } do
		H.waitFor(line, 10, function()
			return string.find(H.log(), line, 1, true)
		end)
	end
	return "screen Shop and shop funnel Opened reported"
end
--@ capture shop
