--!strict

local PlayerData = require(script.Parent.Parent.Parent.Data.PlayerData)

-- Step ids done (Features/Tutorial/Config), PetGiven, Rewarded, and Done once finished (never shown again).
return {
	Template = { Tutorial = {} },
	Validate = function(data: any): boolean
		return data.Tutorial == nil or PlayerData.IsSet(data.Tutorial)
	end,
}
