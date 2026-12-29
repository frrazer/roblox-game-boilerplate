--!strict

local PlayerData = require(script.Parent.Parent.Parent.Data.PlayerData)

-- One UTC day's quests (Features/Quests/Rules): progress and claims per quest id.
return {
	Template = { Quests = { Day = 0, Progress = {}, Claimed = {} } },
	Validate = function(data: any): boolean
		local quests = data.Quests
		if quests == nil then
			return true
		end
		if type(quests) ~= "table" or (quests.Day ~= nil and not PlayerData.IsNatural(quests.Day)) then
			return false
		end
		if quests.Claimed ~= nil and not PlayerData.IsSet(quests.Claimed) then
			return false
		end
		if quests.Progress ~= nil then
			if type(quests.Progress) ~= "table" then
				return false
			end
			for id, progress in quests.Progress do
				if type(id) ~= "string" or not PlayerData.IsNatural(progress) then
					return false
				end
			end
		end
		return true
	end,
}
