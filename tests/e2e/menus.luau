--@ scenario menus
--@ fresh
--@ devices all
-- Every menu with a Hud key, on every device profile: opened with a tap, each tab in turn, every page of it whole and usable by a
-- thumb (H.checkMenu), closed with its Close key. Names no feature: a new page is covered as it is added. Not yet run live.
--@ step Client every menu and tab
do
	local gui = H.ready()
	H.closeMenus()
	local seen = {}
	for _, key in string.split(gui.Hud:GetAttribute("DockKeys"), ",") do
		local name = string.gsub(key, "Button$", "")
		local menu = H.openMenu(name)
		local tabs = {}
		for _, object in menu:FindFirstChild("Tabs", true):GetChildren() do
			if object:IsA("GuiButton") and H.shown(object) then
				table.insert(tabs, (string.gsub(object.Name, "^Tab_", "")))
			end
		end
		for _, tab in tabs do
			H.openTab(menu, tab)
			local _, keys = H.checkMenu(menu)
			seen[`{name}/{tab}`] = #keys
		end
		if #tabs == 0 then
			local _, keys = H.checkMenu(menu)
			seen[name] = #keys
		end
		H.closeMenu(name)
	end
	return seen
end
