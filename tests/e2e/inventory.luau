--@ scenario inventory
--@ fresh
--@ devices all
-- The Inventory menu (Screens/Inventory.luau on the kit Shell, docs/features/pets.md) on every device profile.
-- A run opens it with the Hud key (a tap, like a player), checks the menu holds on the device (panel in the safe
-- area, keys thumb-size and clear of the touch controls), that the open reached the analytics module, then taps
-- the first pet's key twice (unequip and equip again, or the reverse) and checks the server's EquippedPets
-- attribute follows each tap, so the next device run joins with the same team. The starter pet
-- (Pets.Config.StarterPet) gives a fresh player one pet. Not yet run live.
--@ step Server pets loaded
do
	local player = H.player()
	H.waitFor("player data loaded (leaderstats)", 30, function()
		return player:FindFirstChild("leaderstats")
	end)
	local team = H.waitFor("EquippedPets attribute", 15, function()
		local value = player:GetAttribute("EquippedPets")
		return type(value) == "string" and { value = value }
	end)
	return `EquippedPets "{team.value}"`
end
--@ step Client open inventory
do
	local player = H.player()
	H.waitFor("ClientReady", 60, function()
		return player:GetAttribute("ClientReady")
	end)
	H.waitFor("loading screen gone", 15, function()
		return player.PlayerGui:FindFirstChild("Loading") == nil
	end)
	if H.device and H.device.touch then
		H.waitFor("touch Jump button shown", 15, H.touchJump)
	end
	task.wait(1) -- the daily reward window's open tween settles
	local gui = player.PlayerGui
	-- The daily reward window opens by itself on boot and its scrim covers the Hud: close it first, as a player would.
	local daily = gui:FindFirstChild("DailyReward")
	if daily and daily.Enabled then
		H.tap(H.check(daily:FindFirstChild("Close", true), "daily reward window has no Close key"))
		H.waitFor("daily reward window closed", 5, function()
			return not daily.Enabled
		end)
	end
	H.tap(H.check(gui.Hud:FindFirstChild("InventoryButton", true), "Hud InventoryButton missing"))
	local menu = H.waitFor("Inventory menu open", 10, function()
		local found = gui:FindFirstChild("Inventory")
		return found and found:IsA("ScreenGui") and found.Enabled and found
	end)

	H.check(menu.ScreenInsets ~= Enum.ScreenInsets.None, "Inventory ignores the safe area")
	local area = { at = menu.AbsolutePosition, size = menu.AbsoluteSize }
	local function within(object, box)
		local at, size = object.AbsolutePosition, object.AbsoluteSize
		return at.X >= box.at.X - 0.5
			and at.Y >= box.at.Y - 0.5
			and at.X + size.X <= box.at.X + box.size.X + 0.5
			and at.Y + size.Y <= box.at.Y + box.size.Y + 0.5
	end
	local function overlaps(a, b)
		local p, s, q, t = a.AbsolutePosition, a.AbsoluteSize, b.AbsolutePosition, b.AbsoluteSize
		return p.X < q.X + t.X and q.X < p.X + s.X and p.Y < q.Y + t.Y and q.Y < p.Y + s.Y
	end
	local panel = H.check(menu:FindFirstChild("Panel", true), "Inventory has no kit Shell panel")
	H.check(within(panel, area), "Inventory panel leaves the safe area")
	local panelBox = { at = panel.AbsolutePosition, size = panel.AbsoluteSize }
	local controls = H.touchControls()
	H.check(panel:FindFirstChild("PetsHeader", true), "Inventory has no Pets header row")
	H.check(panel:FindFirstChild("ItemsHeader", true), "Inventory has no Items header row")
	local close = H.check(panel:FindFirstChild("Close", true), "Inventory has no Close key")
	local pet = H.waitFor("a pet row", 10, function()
		for _, row in panel:GetDescendants() do
			if row:IsA("Frame") and string.match(row.Name, "^Pet_") then
				return row
			end
		end
		return nil
	end)
	local keys = { close, H.check(pet:FindFirstChild("Action", true), `{pet.Name} has no Action key`) }
	for _, key in keys do
		local size = key.AbsoluteSize
		H.check(size.X >= 44 and size.Y >= 44, `{key.Name} is {size.X} x {size.Y} px, under a thumb target`)
		H.check(within(key, panelBox), `{key.Name} key leaves the panel`)
		for _, control in controls do
			H.check(not overlaps(key, control), `{key.Name} key under the touch {control.Name}`)
		end
	end
	local rows = {}
	for _, row in panel:GetDescendants() do
		if row:IsA("Frame") and row:FindFirstChild("Title") then
			table.insert(rows, row.Name)
		end
	end
	task.wait(0.5) -- the Shell's open pop settles before the capture
	return { device = H.device and H.device.name, firstPet = pet.Name, rows = rows }
end
--@ capture inventory
--@ step Server screen reported
do
	H.waitFor("[Analytics] screen Inventory", 15, function()
		return string.find(H.log(), "[Analytics] screen Inventory", 1, true)
	end)
	return "screen Inventory reported through TelemetryService"
end
--@ step Client equip and unequip
do
	local player = H.player()
	local panel = player.PlayerGui.Inventory:FindFirstChild("Panel", true)
	local function firstPetKey()
		for _, row in panel:GetDescendants() do
			if row:IsA("Frame") and string.match(row.Name, "^Pet_") then
				local key = row:FindFirstChild("Action", true)
				local label = key and key:FindFirstChild("Label", true)
				return key, label and label.Text, row.Name
			end
		end
		return nil
	end
	-- Rows are rebuilt on every data change, so each tap looks the key up again and waits for the server's answer.
	local function toggle()
		local key, word, row = firstPetKey()
		H.check(key and word, "no pet row key")
		local before = player:GetAttribute("EquippedPets")
		H.tap(key)
		H.waitFor(`EquippedPets changes after {word} on {row}`, 5, function()
			return player:GetAttribute("EquippedPets") ~= before
		end)
		local after = player:GetAttribute("EquippedPets")
		local nextWord = H.waitFor("pet key redrawn", 5, function()
			local _, text = firstPetKey()
			return text and text ~= word and text
		end)
		return { tapped = word, before = before, after = after, nextWord = nextWord }
	end
	local first = toggle()
	local second = toggle()
	H.check(
		player:GetAttribute("EquippedPets") == first.before,
		`two taps left EquippedPets {player:GetAttribute("EquippedPets")}, joined with {first.before}`
	)
	return { first = first, second = second }
end
--@ step Client close
do
	local gui = H.player().PlayerGui
	local close = gui.Inventory:FindFirstChild("Close", true)
	local inset = game:GetService("GuiService"):GetGuiInset()
	local at, size = close.AbsolutePosition, close.AbsoluteSize
	local input = game:GetService("VirtualInputManager")
	input:SendMouseButtonEvent(at.X + size.X / 2 + inset.X, at.Y + size.Y / 2 + inset.Y, 0, true, game, 0)
	task.wait(0.05)
	input:SendMouseButtonEvent(at.X + size.X / 2 + inset.X, at.Y + size.Y / 2 + inset.Y, 0, false, game, 0)
	H.waitFor("Inventory closed", 5, function()
		return not gui.Inventory.Enabled
	end)
	return "Inventory closed with its Close key"
end
