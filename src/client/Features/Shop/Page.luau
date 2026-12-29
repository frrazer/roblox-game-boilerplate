--!strict

-- Coin purchases (docs/features/shop.md): one card per Features/Inventory/Catalog item, today's discounted deal first with
-- its real time left (the UTC day). The footer says what is missing when short. The server decides every purchase.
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
	local function buy(item: Catalog.Item, price: number)
		context.Request(function()
			return Packets.BuyItem:Fire(item.Id, price)
		end, function(ok: boolean, reason: any)
			return MESSAGES[reason] or tostring(reason), if ok then "Purchase" else nil
		end)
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
		Tab = "Items",
		Icon = "Hat",
		-- Until the shop is opened once this session.
		Badge = function(): boolean
			return not seen
		end,
		Opened = function()
			seen = true
			Packets.ShopOpened:Fire()
		end,
		Cards = function(): { UI.CardProps }
			local cards: { UI.CardProps } = {}
			local cash = context.Data({ "Cash" })
			local coins = if type(cash) == "number" then cash else 0
			local deal = DailyDeal.ItemId(today(), Catalog.Items)
			for _, item in Catalog.Items do
				if not offered(item) then
					continue
				end
				local owned = context.Data({ "Inventory", item.Id }) == true
				local price = DailyDeal.Price(item, today(), Catalog.Items, Config.DealDiscount)
				local missing = price - coins
				local onSale = item.Id == deal and not owned
				local left = clock(DailyDeal.SecondsLeft(workspace:GetServerTimeNow()))
				table.insert(
					cards,
					-- The deal leads.
					if onSale then 1 else #cards + 1,
					{
						Name = `Item_{item.Id}`,
						Icon = item.Icon,
						Tone = if onSale then "Deal" else item.Rarity,
						Hero = onSale,
						Title = item.Name,
						Price = if owned then nil else tostring(price),
						Was = if onSale and price < item.Price then tostring(item.Price) else nil,
						Text = if owned then "Owned" else nil,
						Tag = if onSale then `-{math.round(Config.DealDiscount * 100)}%` else nil,
						Ribbon = if onSale then "Deal" else nil,
						Timer = if onSale then left else nil,
						Mark = if owned then "Equipped" else nil,
						Note = if owned
							then "You already own this"
							elseif missing > 0 then `{missing} more coins to go`
							elseif onSale then "Limited-time offer"
							else item.Rarity,
						Action = {
							Name = "Buy",
							Text = if owned then "Owned" else "Buy",
							Icon = if owned then nil else "Coin",
							Price = if owned then nil else tostring(price),
							Enabled = not owned and missing <= 0,
							OnClick = function()
								buy(item, price)
							end,
						},
					} :: UI.CardProps
				)
			end
			return cards
		end,
	}
end
