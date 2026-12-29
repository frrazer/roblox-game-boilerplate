--!strict

-- Coin purchases (docs/features/shop.md): today's discounted deal with its real time left (the UTC day), then every
-- Features/Inventory/Catalog item; "Need N" when short, Owned once bought. The server decides every purchase.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalog = require(ReplicatedStorage.Features.Inventory.Catalog)
local Config = require(ReplicatedStorage.Features.Shop.Config)
local DailyDeal = require(ReplicatedStorage.Features.Shop.DailyDeal)
local Packets = require(ReplicatedStorage.Features.Shop.Packets)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Parent.Controllers.UIController.Types)

local MESSAGES: { [string]: string } = {
	Ok = "Purchased!",
	NotEnoughCash = "Not enough coins.",
	AlreadyOwned = "You already own this.",
	PriceChanged = "The price changed. Check it and try again.",
	UnknownItem = "This item is not for sale.",
	NotLoaded = "Still loading, try again.",
	Unavailable = "This offer is not available in your region.",
	TooFast = "One moment, then try again.",
}

local function clock(seconds: number): string
	return string.format("%02d:%02d:%02d", seconds // 3600, seconds % 3600 // 60, seconds % 60)
end

return function(context: Types.Context): Types.Page
	local player = Players.LocalPlayer
	local seen = false

	local function today(): number
		return DailyDeal.Today(workspace:GetServerTimeNow())
	end
	local function buy(item: Catalog.Item, price: number, missing: number)
		if missing > 0 then
			context.Controllers.SoundController:PlaySfx("Error")
			context.Notify(`You need {missing} more coins.`)
			return
		end
		context.Request(function()
			return Packets.BuyItem:Fire(item.Id, price)
		end, function(ok: boolean, reason: any)
			return MESSAGES[reason] or tostring(reason), if ok then "Purchase" else nil
		end)
	end
	local function itemRow(name: string, item: Catalog.Item, text: string): UI.RowProps
		local action: UI.ButtonProps
		if context.Data({ "Inventory", item.Id }) == true then
			action = { Text = "Owned", Icon = "Check", Variant = "Secondary", Enabled = false }
		else
			local price = DailyDeal.Price(item, today(), Catalog.Items, Config.DealDiscount)
			local cash = context.Data({ "Cash" })
			local missing = price - (if type(cash) == "number" then cash else 0)
			action = {
				Text = if missing > 0 then `Need {missing}` else tostring(price),
				Icon = "Coin",
				Variant = if missing > 0 then "Danger" else "Gold",
				OnClick = function()
					buy(item, price, missing)
				end,
			}
		end
		return { Name = name, Icon = "Star", Title = item.Name, Text = text, Action = action }
	end
	-- Paid random items stay hidden until ComplianceService says they are allowed here.
	local function offered(item: Catalog.Item): boolean
		return not item.Random
			or (
				player:GetAttribute("PolicyLoaded") == true
				and player:GetAttribute("PaidRandomItemsRestricted") ~= true
			)
	end

	return {
		Name = "Shop",
		Menu = "Shop",
		Order = 1,
		-- Until the shop is opened once this session.
		Badge = function(): string?
			return if seen then nil else "SALE"
		end,
		Opened = function()
			seen = true
			Packets.ShopOpened:Fire()
		end,
		Render = function(): { UI.RowProps }
			local rows: { UI.RowProps } = {}
			local deal = Catalog.ById[DailyDeal.ItemId(today(), Catalog.Items) or ""]
			if deal and offered(deal) then
				table.insert(
					rows,
					{
						Name = "DealSection",
						Icon = "Clock",
						Title = "Deal of the day",
						Text = "A new deal every day at 00:00 UTC",
					} :: UI.RowProps
				)
				local left = clock(DailyDeal.SecondsLeft(workspace:GetServerTimeNow()))
				table.insert(
					rows,
					itemRow("Deal", deal, `-{math.round(Config.DealDiscount * 100)}% today, {left} left`)
				)
			end
			table.insert(
				rows,
				{
					Name = "ItemsSection",
					Icon = "Shop",
					Title = "Items",
					Text = "Bought with coins",
				} :: UI.RowProps
			)
			for _, item in Catalog.Items do
				if offered(item) then
					table.insert(rows, itemRow(`Item_{item.Id}`, item, item.Rarity))
				end
			end
			return rows
		end,
	}
end
