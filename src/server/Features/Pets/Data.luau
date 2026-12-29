--!strict

local PlayerData = require(script.Parent.Parent.Parent.Data.PlayerData)

-- Owned copies per pet id, and the equipped ids in slot order (one entry per copy). PetService cleans unknown or
-- over-equipped entries on load; only the shape is checked here.
return {
	Template = { Pets = { Owned = {}, Equipped = {} } },
	Validate = function(data: any): boolean
		local pets = data.Pets
		if pets == nil then
			return true
		end
		if
			type(pets) ~= "table"
			or type(pets.Owned or {}) ~= "table"
			or type(pets.Equipped or {}) ~= "table"
		then
			return false
		end
		for id, count in pets.Owned or {} do
			if type(id) ~= "string" or not PlayerData.IsNatural(count) then
				return false
			end
		end
		for _, id in pets.Equipped or {} do
			if type(id) ~= "string" then
				return false
			end
		end
		return true
	end,
}
