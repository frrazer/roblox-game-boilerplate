--@ scenario codes
--@ fresh
--@ devices all
-- Promo codes (Rewards menu, Codes tab, docs/features/social-and-rewards.md) on every device profile: the text field
-- and its Redeem key, and a wrong code answered by the server with a toast and no coins. Not yet run live.
--@ step Client codes open
do
	H.ready()
	H.closeMenus()
	local panel, keys = H.checkMenu(H.openMenu("Rewards", "Codes"))
	local input = H.check(panel:FindFirstChildWhichIsA("TextBox", true), "no code field")
	H.checkKey(input, panel)
	return { device = H.device and H.device.name, keys = keys }
end
--@ capture codes
--@ step Client wrong code
do
	local gui = H.player().PlayerGui
	local cash = gui.Hud:FindFirstChild("Cash", true).Text
	gui.Rewards:FindFirstChildWhichIsA("TextBox", true).Text = "QA-NOT-A-CODE"
	H.tap(gui.Rewards:FindFirstChild("Redeem", true))
	local answer = H.waitFor("the server's answer", 5, function()
		local toast = gui.Notifications:FindFirstChild("Toast", true)
		return toast and toast:FindFirstChild("Label", true).Text
	end)
	H.check(gui.Hud:FindFirstChild("Cash", true).Text == cash, "a wrong code paid coins")
	return answer
end
