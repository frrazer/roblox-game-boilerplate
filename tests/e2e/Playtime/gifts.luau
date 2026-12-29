--@ scenario gifts
--@ fresh
--@ devices all
-- The playtime gifts (Rewards menu, Gifts tab, docs/features.md) on every device profile: one row and key per
-- Features/Playtime/Config entry.
--@ step Client gifts open
do
	H.ready()
	H.closeMenus()
	local panel, keys = H.checkMenu(H.openMenu("Rewards", "Gifts"))
	for index in H.feature("Playtime", "Config") do
		local row = H.check(panel:FindFirstChild(`Gift{index}`, true), `gift row {index} missing`)
		H.check(row:FindFirstChild("Claim", true), `gift {index} has no key`)
	end
	return { device = H.device and H.device.name, keys = keys }
end
--@ capture gifts
