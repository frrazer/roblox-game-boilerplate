--@ scenario robux
--@ fresh
--@ devices all
-- The Robux offers in the Shop (Features/Robux/Page.luau, docs/features/shop.md) on every device profile: a Coins tab of coin packs and a
-- Passes tab of game passes, one card each. Every Monetization id ships as a placeholder (0), so each key reads "Soon" and a tap only
-- notifies: no prompt and no purchase ever happens here. Real prompts and receipts are live-only (test universe,
-- docs/release.md). Not yet run live.
--@ step Client offers shown
do
	H.ready()
	H.closeMenus()
	local menu = H.openMenu("Shop", "Passes")
	local soon = {}
	local monetization = H.feature("Robux", "Monetization")
	for _, tab in
		{
			{ Name = "Passes", Kind = "Pass", Offers = monetization.GamePasses },
			{ Name = "Coins", Kind = "Product", Offers = monetization.CoinPacks },
		}
	do
		H.openTab(menu, tab.Name)
		H.checkMenu(menu)
		for name, offer in tab.Offers do
			local id = `{tab.Kind}_{name}`
			local card = H.check(H.item(menu, id), `offer card {id} missing`)
			if offer.Id == 0 then
				H.tap(card)
				task.wait(0.2)
				local word = menu:FindFirstChild("Buy", true):FindFirstChild("Label", true).Text
				H.check(word == "SOON", `placeholder {id} reads {word}, not SOON`)
				table.insert(soon, id)
			end
		end
	end
	return { device = H.device and H.device.name, placeholders = soon }
end
--@ capture robux
--@ step Client placeholder never prompts
do
	local gui = H.player().PlayerGui
	local shop = gui.Shop
	local monetization = H.feature("Robux", "Monetization")
	local first, firstOrder = nil, math.huge
	for name, pack in monetization.CoinPacks do
		if pack.Id == 0 and pack.Order < firstOrder then
			first, firstOrder = name, pack.Order
		end
	end
	if not first then
		return "no placeholder coin pack: nothing to check"
	end
	H.tap(H.check(H.item(shop, `Product_{first}`), `offer card Product_{first} missing`))
	task.wait(0.2)
	H.tap(shop:FindFirstChild("Buy", true))
	H.waitFor("Coming soon notification", 5, function()
		for _, object in gui:GetDescendants() do
			if
				object:IsA("TextLabel")
				and string.find(object.Text, "COMING SOON", 1, true)
				and H.shown(object)
			then
				return true
			end
		end
		return false
	end)
	H.closeMenu("Shop")
	return `Product_{first} notified Coming soon, Shop closed`
end
--@ step Server no prompt
do
	-- A placeholder never reaches the server's prompt path, so nothing about a prompt is logged.
	H.check(not string.find(H.log(), "[OfferService] Prompt", 1, true), "a prompt was attempted")
	return "no prompt attempted"
end
