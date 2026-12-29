--!strict

local PlayerData = require(script.Parent.Parent.Parent.Data.PlayerData)

-- Owned catalog items (Catalog id -> true) and the one equipped, "" for none.
return {
	Template = { Inventory = {}, Equipped = "" },
	Validate = function(data: any): boolean
		return (data.Inventory == nil or PlayerData.IsSet(data.Inventory))
			and (data.Equipped == nil or type(data.Equipped) == "string")
	end,
}
