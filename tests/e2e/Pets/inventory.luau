--@ scenario inventory
--@ fresh
--@ devices all
-- The Inventory menu (Features/Pets/Page.luau, docs/features/pets.md) on every device profile.
-- A run opens it with the Hud key (a tap, like a player), checks the menu holds on the device (panel in the safe
-- area, keys thumb-size and clear of the touch controls), that the open reached the analytics module, then taps
-- the put-forward pet's key twice (unequip and equip again, or the reverse) and checks the server's EquippedPets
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
	local pet = H.waitFor("a pet card", 10, function()
		for _, card in panel:FindFirstChild("Body", true):GetChildren() do
			if string.match(card.Name, "^Pet_") then
				return card
			end
		end
		return nil
	end)
	H.check(pet:FindFirstChildWhichIsA("ViewportFrame", true), `{pet.Name} does not show the pet`)
	H.check(panel:FindFirstChild("Action", true), "no Equip key")
	task.wait(0.5) -- the Shell's open pop settles before the capture
	return { device = H.device and H.device.name, firstPet = pet.Name }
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
	local function petKey()
		local key = panel:FindFirstChild("Action", true)
		return key, key and key:FindFirstChild("Label", true).Text
	end
	-- Each tap waits for the server's answer.
	local function toggle()
		local key, word = petKey()
		H.check(key and word, "no Equip key")
		local before = player:GetAttribute("EquippedPets")
		H.tap(key)
		H.waitFor(`EquippedPets changes after {word}`, 5, function()
			return player:GetAttribute("EquippedPets") ~= before
		end)
		local after = player:GetAttribute("EquippedPets")
		local nextWord = H.waitFor("pet key redrawn", 5, function()
			local _, text = petKey()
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
--@ step Client wearables
do
	local menu = H.player().PlayerGui.Inventory
	H.openTab(menu, "Wearables")
	H.checkMenu(menu)
	return "wearables shown"
end
--@ capture wearables
--@ step Client close
do
	H.closeMenu("Inventory")
	return "Inventory closed with its Close key"
end
