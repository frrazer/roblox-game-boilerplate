--!strict

-- The catalog items the player can wear: the owned ones to put on or take off, the others faded, with the way to the
-- Shop. The server decides every change (InventoryService).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalog = require(ReplicatedStorage.Features.Inventory.Catalog)
local Packets = require(ReplicatedStorage.Features.Inventory.Packets)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Parent.Controllers.UIController.Types)

return function(context: Types.Context): Types.Page
	local function sold(): boolean
		for _, menu in context.Menus() do
			if menu.Name == "Shop" then
				return true
			end
		end
		return false
	end

	return {
		Name = "Items",
		Menu = "Inventory",
		Tab = "Wearables",
		Icon = "Hat",
		Order = 2,
		Empty = "No items yet",
		Cards = function(): { UI.CardProps }
			local inventory = context.Data({ "Inventory" })
			local equipped = context.Data({ "Equipped" })
			local shop = sold()
			local cards: { UI.CardProps } = {}
			for _, item in Catalog.Items do
				local owned = type(inventory) == "table" and inventory[item.Id] == true
				local on = owned and equipped == item.Id
				if not owned and (item.Random or not shop) then
					continue
				end
				table.insert(
					cards,
					{
						Name = item.Id,
						Icon = item.Icon,
						Tone = item.Rarity,
						Title = item.Name,
						Text = if on then "Wearing" elseif owned then "Owned" else "In the Shop",
						Mark = if on then "Equipped" elseif owned then nil else "Lock",
						Dim = not owned,
						Selected = on,
						Action = if owned
							then {
								Name = "Equip",
								Text = if on then "Take off" else "Wear",
								Variant = if on then "Secondary" else "Primary",
								OnClick = function()
									context.Request(function()
										return Packets.Equip:Fire(if on then "" else item.Id)
									end)
								end,
							}
							else {
								Name = "OpenShop",
								Text = "Open Shop",
								OnClick = function()
									context.Open("Shop")
								end,
							},
					} :: UI.CardProps
				)
			end
			return cards
		end,
	}
end
