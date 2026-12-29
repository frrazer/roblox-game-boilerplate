--!strict

-- The owned catalog items, each with its Equip key. The server decides every change (InventoryService).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalog = require(ReplicatedStorage.Features.Inventory.Catalog)
local Packets = require(ReplicatedStorage.Features.Inventory.Packets)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Parent.Controllers.UIController.Types)

return function(context: Types.Context): Types.Page
	return {
		Name = "Items",
		Menu = "Inventory",
		Order = 2,
		Render = function(): { UI.RowProps }
			local owned = context.Data({ "Inventory" })
			local equipped = context.Data({ "Equipped" })
			local items = {}
			for _, item in Catalog.Items do
				if type(owned) == "table" and owned[item.Id] == true then
					table.insert(items, item)
				end
			end
			table.sort(items, function(a, b)
				return a.Order < b.Order
			end)
			local rows: { UI.RowProps } = {
				{
					Name = "ItemsHeader",
					Icon = "Shop",
					Title = "Items",
					Text = if #items == 0 then "No items yet." else "Tap one to wear it",
				},
			}
			for _, item in items do
				local on = equipped == item.Id
				table.insert(
					rows,
					{
						Name = item.Id,
						Icon = if on then "Check" else nil,
						Title = item.Name,
						Action = {
							Name = "Equip",
							Text = if on then "Equipped" else "Equip",
							Variant = if on then "Secondary" else "Primary",
							OnClick = function()
								context.Request(function()
									return Packets.Equip:Fire(if on then "" else item.Id)
								end)
							end,
						},
					} :: UI.RowProps
				)
			end
			return rows
		end,
	}
end
