--@ scenario robux
--@ fresh
--@ devices all
-- The Robux offers in the Shop (Features/Robux/Page.luau, docs/features/shop.md) on every device profile: one row per
-- coin pack and game pass. Every Monetization id ships as a placeholder (0), so each key reads "Soon" and a tap only
-- notifies: no prompt and no purchase ever happens here. Real prompts and receipts are live-only (test universe,
-- docs/release.md). Not yet run live.
--@ step Client offers shown
do
	H.ready()
	H.closeMenus()
	local menu = H.openMenu("Shop")
	local body = H.checkMenu(menu):FindFirstChild("Body", true)
	for _, name in { "ProductsSection", "PassesSection" } do
		H.check(body:FindFirstChild(name, true), `Shop section {name} missing`)
	end
	local soon = {}
	local monetization = H.feature("Robux", "Monetization")
	for kind, list in { Product = monetization.CoinPacks, Pass = monetization.GamePasses } do
		for name, offer in list do
			local row = H.check(body:FindFirstChild(`{kind}_{name}`, true), `offer row {kind}_{name} missing`)
			if offer.Id == 0 then
				local key = H.check(row:FindFirstChildWhichIsA("GuiButton", true), `{kind}_{name} has no key`)
				local word = key:FindFirstChild("Label", true).Text
				H.check(word == "Soon", `placeholder {kind}_{name} reads {word}, not Soon`)
				table.insert(soon, `{kind}_{name}`)
			end
		end
	end
	H.reveal(body:FindFirstChild("PassesSection", true))
	return { device = H.device and H.device.name, placeholders = soon }
end
--@ capture robux
--@ step Client placeholder never prompts
do
	local gui = H.player().PlayerGui
	local shop = gui.Shop
	local panel = shop:FindFirstChild("Panel", true)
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
	local body = panel:FindFirstChild("Body", true)
	local row = H.check(body:FindFirstChild(`Product_{first}`, true), `offer row Product_{first} missing`)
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
	H.closeMenu("Shop")
	return `Product_{first} notified Coming soon, Shop closed`
end
--@ step Server no prompt
do
	-- A placeholder never reaches the server's prompt path, so nothing about a prompt is logged.
	H.check(not string.find(H.log(), "[OfferService] Prompt", 1, true), "a prompt was attempted")
	return "no prompt attempted"
end
