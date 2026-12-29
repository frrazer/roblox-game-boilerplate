--@ scenario shop
--@ fresh
--@ devices all
-- The Shop (Features/Shop/Page.luau, docs/features/shop.md) on every device profile: opened with the Hud Shop key, it
-- shows one card per catalog item, every key usable by a thumb, and the open reaches the analytics module. Not yet run
-- live.
--@ step Client open shop
do
	H.ready()
	H.closeMenus()
	local menu = H.openMenu("Shop", "Items")
	local _, keys = H.checkMenu(menu)
	for _, item in H.feature("Inventory", "Catalog").Items do
		if not item.Random then
			H.check(H.item(menu, `Item_{item.Id}`), `item card {item.Id} missing`)
		end
	end
	H.check(menu:FindFirstChild("Buy", true), "the Shop has no main action")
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
