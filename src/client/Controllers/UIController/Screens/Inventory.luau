--!strict

-- The Inventory menu on the kit Shell (docs/design-system.md, docs/features/pets.md): a Pets header with the
-- equip slots and inventory capacity in use, one Row per owned pet copy (equipped copies first, a check icon)
-- with an Equip/Unequip key named "Action", then the owned shop items with their Equip key. The server decides
-- every change (PetService through EquipPet, InventoryService through Equip); rows redraw from replicated data.
-- assets/ui/Inventory.model.json is an empty ScreenGui.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packets = require(ReplicatedStorage.Packets)
local ShopCatalog = require(ReplicatedStorage.Config.ShopCatalog)
local Trove = require(ReplicatedStorage.Packages.Trove)
local UI = require(script.Parent.Parent.Parent.Parent:WaitForChild("UI"))
local Types = require(script.Parent.Parent.Types)
-- feature: pets
local PetConfig = require(ReplicatedStorage.Pets.Config)
local PetRules = require(ReplicatedStorage.Pets.Rules)

-- What a refused pet request tells the player (Pets.Rules results).
local REFUSED: { [string]: string } = {
	SlotsFull = `All {PetConfig.EquipSlots} pet slots are in use. Unequip one first.`,
	AllEquipped = "Every copy of this pet is already following you.",
	NotOwned = "You do not own this pet.",
	NotEquipped = "This pet is not equipped.",
}
-- end feature: pets

local Inventory = {}

function Inventory.new(context: Types.Context, gui: ScreenGui): Types.Screen
	local trove = Trove.new()
	local controllers = context.Controllers
	local data = controllers.DataController
	local busy = false
	local shell = trove:Add(UI.Shell.new({
		Gui = gui,
		Title = "Inventory",
		Icon = "Inventory",
		Colour = "Orange",
		OnClose = function()
			context.Close("Inventory")
		end,
	}))

	-- One request at a time; the reply's refusal reason becomes a notification.
	local function send(fire: () -> (any, any), refused: (reason: any) -> string?)
		if busy then
			return
		end
		busy = true
		controllers.SoundController:PlaySfx("Click")
		task.spawn(function()
			local ok, reason = fire()
			busy = false
			if ok == nil then
				context.Notify("No answer, try again.")
			elseif ok == false then
				local text = refused(reason)
				if text then
					context.Notify(text)
				end
			end
		end)
	end

	local function render()
		shell:Clear()
		local order = 0
		local function nextOrder(): number
			order += 1
			return order
		end

		-- feature: pets
		local saved = data:Get({ "Pets" })
		local pets = if type(saved) == "table" then PetRules.Clean(saved, PetConfig) else PetRules.New()
		shell:Add(UI.Row.new({
			LayoutOrder = nextOrder(),
			Name = "PetsHeader",
			Icon = "Star",
			Title = "Pets",
			Text = `Following {#pets.Equipped}/{PetConfig.EquipSlots} · Owned {PetRules.Count(pets)}/{PetConfig.Capacity}`,
		}))
		local entries = PetRules.Entries(pets, PetConfig)
		if #entries == 0 then
			shell:Add(UI.Row.new({
				LayoutOrder = nextOrder(),
				Name = "NoPets",
				Title = "No pets yet",
				Text = "Pets you collect show here.",
			}))
		end
		local slotsFull = #pets.Equipped >= PetConfig.EquipSlots
		for _, entry in entries do
			shell:Add(UI.Row.new({
				LayoutOrder = nextOrder(),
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
						send(function()
							return Packets.EquipPet:Fire(entry.Id, not entry.Equipped)
						end, function(reason: any)
							return REFUSED[reason] or "Try again in a moment."
						end)
					end,
				},
			}))
		end
		-- end feature: pets

		local owned = data:Get({ "Inventory" })
		local equipped = data:Get({ "Equipped" })
		local items = {}
		for _, item in ShopCatalog.Items do
			if type(owned) == "table" and owned[item.Id] == true then
				table.insert(items, item)
			end
		end
		table.sort(items, function(a, b)
			return a.Order < b.Order
		end)
		shell:Add(UI.Row.new({
			LayoutOrder = nextOrder(),
			Name = "ItemsHeader",
			Icon = "Shop",
			Title = "Items",
			Text = if #items == 0 then "Buy items in the shop to fill this list." else "From the shop",
		}))
		for _, item in items do
			local isEquipped = equipped == item.Id
			shell:Add(UI.Row.new({
				LayoutOrder = nextOrder(),
				Name = item.Id,
				Icon = if isEquipped then "Check" else nil,
				Title = item.Name,
				Action = {
					Name = "Equip",
					Text = if isEquipped then "Equipped" else "Equip",
					Variant = if isEquipped then "Secondary" else "Primary",
					OnClick = function()
						send(function()
							return Packets.Equip:Fire(if isEquipped then "" else item.Id)
						end, function()
							return nil
						end)
					end,
				},
			}))
		end
	end

	-- feature: pets
	trove:Add(data:Observe({ "Pets" }, render))
	-- end feature: pets
	trove:Add(data:Observe({ "Inventory" }, render))
	trove:Add(data:Observe({ "Equipped" }, render))

	return {
		Modal = true,
		StartsOpen = false,
		Open = function(_self: Types.Screen)
			shell:Open()
		end,
		Close = function(_self: Types.Screen)
			shell:Close()
		end,
		Destroy = function(_self: Types.Screen)
			trove:Destroy()
		end,
	}
end

return Inventory
