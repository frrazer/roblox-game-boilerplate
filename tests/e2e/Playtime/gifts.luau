--@ scenario gifts
--@ fresh
--@ devices all
-- The playtime gifts (Rewards menu, Gifts tab, docs/features.md) on every device profile: one row per
-- Features/Playtime/Config entry.
--@ step Client gifts open
do
	H.ready()
	H.closeMenus()
	local panel, keys = H.checkMenu(H.openMenu("Rewards", "Gifts"))
	for index in H.feature("Playtime", "Config") do
		H.check(H.item(panel, `Gift{index}`), `gift row {index} missing`)
	end
	return { device = H.device and H.device.name, keys = keys }
end
--@ capture gifts
