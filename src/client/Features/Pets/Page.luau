--!strict

-- The player's pets in the Inventory menu: a header with the equip slots and capacity in use, then one row per owned
-- copy (equipped copies first) with its Equip key, named "Action". The server decides every change (PetService).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Features.Pets.Config)
local Packets = require(ReplicatedStorage.Features.Pets.Packets)
local Rules = require(ReplicatedStorage.Features.Pets.Rules)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Parent.Controllers.UIController.Types)

-- What a refused pet request tells the player (Rules results).
local REFUSED: { [string]: string } = {
	SlotsFull = `All {Config.EquipSlots} pet slots are in use. Unequip one first.`,
	AllEquipped = "Every copy of this pet is already following you.",
	NotOwned = "You do not own this pet.",
	NotEquipped = "This pet is not equipped.",
}

return function(context: Types.Context): Types.Page
	local function equip(id: string, on: boolean)
		context.Request(function()
			return Packets.EquipPet:Fire(id, on)
		end, function(ok: boolean, reason: any)
			return if ok then nil else REFUSED[reason] or "Try again in a moment.", nil
		end)
	end

	return {
		Name = "Pets",
		Menu = "Inventory",
		Order = 1,
		Render = function(): { UI.RowProps }
			local saved = context.Data({ "Pets" })
			local pets = if type(saved) == "table" then Rules.Clean(saved, Config) else Rules.New()
			local rows: { UI.RowProps } = {
				{
					Name = "PetsHeader",
					Icon = "Star",
					Title = "Pets",
					Text = `Following {#pets.Equipped}/{Config.EquipSlots} · Owned {Rules.Count(pets)}/{Config.Capacity}`,
				},
			}
			local entries = Rules.Entries(pets, Config)
			if #entries == 0 then
				table.insert(
					rows,
					{ Name = "NoPets", Title = "No pets yet", Text = "Pets you collect show here." }
				)
			end
			local slotsFull = #pets.Equipped >= Config.EquipSlots
			for _, entry in entries do
				table.insert(
					rows,
					{
						Name = `Pet_{entry.Id}_{entry.Copy}`,
						Icon = if entry.Equipped then "Check" else nil,
						Title = entry.Name,
						Text = if entry.Equipped then "Following you" else nil,
						Action = {
							Name = "Action",
							Text = if entry.Equipped then "Unequip" else "Equip",
							Variant = if entry.Equipped then "Secondary" else "Primary",
							Enabled = entry.Equipped or not slotsFull,
							OnClick = function()
								equip(entry.Id, not entry.Equipped)
							end,
						},
					} :: UI.RowProps
				)
			end
			return rows
		end,
	}
end
