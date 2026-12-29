--@ scenario inventory
--@ fresh
--@ devices all
-- The Inventory menu (Features/Pets/Page.luau, docs/features/pets.md) on every device profile.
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
	H.ready()
	H.closeMenus()
	local panel = H.checkMenu(H.openMenu("Inventory"))
	H.check(panel:FindFirstChild("PetsHeader", true), "Inventory has no Pets header row")
	local pet = H.waitFor("a pet row", 10, function()
		for _, row in panel:GetDescendants() do
			if row:IsA("Frame") and string.match(row.Name, "^Pet_") then
				return row
			end
		end
		return nil
	end)
	H.check(pet:FindFirstChild("Action", true), `{pet.Name} has no Action key`)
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
	H.closeMenu("Inventory")
	return "Inventory closed with its Close key"
end
