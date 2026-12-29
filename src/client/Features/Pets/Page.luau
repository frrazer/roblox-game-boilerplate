--!strict

-- The player's pets in the Inventory menu: one card per owned copy (equipped copies first) showing the pet itself, and an
-- Equip key named "Action". The server decides every change (PetService).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Features.Pets.Config)
local Packets = require(ReplicatedStorage.Features.Pets.Packets)
local Rules = require(ReplicatedStorage.Features.Pets.Rules)
local UI = require(script.Parent.Parent.Parent.UI)
local Body = require(script.Parent.Body)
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
		Tab = "Pets",
		Icon = "Paw",
		Size = "Small",
		Empty = "No pets yet",
		Cards = function(): { UI.CardProps }
			local saved = context.Data({ "Pets" })
			local pets = if type(saved) == "table" then Rules.Clean(saved, Config) else Rules.New()
			local slotsFull = #pets.Equipped >= Config.EquipSlots
			local note = `{#pets.Equipped} of {Config.EquipSlots} following you`
			local cards: { UI.CardProps } = {}
			local offered = false
			for _, entry in Rules.Entries(pets, Config) do
				-- Put forward the first pet that can be equipped now.
				local offer = not (entry.Equipped or slotsFull or offered)
				offered = offered or offer
				table.insert(
					cards,
					{
						Name = `Pet_{entry.Id}_{entry.Copy}`,
						Model = function()
							return Body.Build(entry.Id)
						end,
						Text = entry.Name,
						About = entry.Name,
						Tone = "Common",
						Selected = offer,
						Mark = if entry.Equipped then "Equipped" else nil,
						Note = note,
						Action = {
							Name = "Action",
							Text = if entry.Equipped then "Unequip" else "Equip",
							Variant = if entry.Equipped then "Secondary" else "Primary",
							Enabled = entry.Equipped or not slotsFull,
							OnClick = function()
								equip(entry.Id, not entry.Equipped)
							end,
						},
					} :: UI.CardProps
				)
			end
			return cards
		end,
	}
end
