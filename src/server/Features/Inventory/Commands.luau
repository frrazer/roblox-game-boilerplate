--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalog = require(ReplicatedStorage.Features.Inventory.Catalog)

return {
	Commands = {
		unlock = function(player: Player, _args: { string }, services: any): string
			for _, item in Catalog.Items do
				services.DataService:Set(player, { "Inventory", item.Id }, true)
			end
			return "All shop items unlocked"
		end,
	},
	Reset = function(player: Player, services: any): string
		services.DataService:Set(player, { "Inventory" }, {})
		services.DataService:Set(player, { "Equipped" }, "")
		return "inventory, equipped item"
	end,
}
