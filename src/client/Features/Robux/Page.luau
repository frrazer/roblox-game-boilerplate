--!strict

-- Robux offers in the Shop menu: coin packs (developer products) and game passes from Features/Robux/Monetization.
-- Prices come from Roblox at runtime; a placeholder id (0) or a missing price shows "Soon" and never prompts. The
-- server validates each offer and opens the prompt (OfferService).
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Monetization = require(ReplicatedStorage.Features.Robux.Monetization)
local Packets = require(ReplicatedStorage.Features.Robux.Packets)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Parent.Controllers.UIController.Types)

local ROBUX = "\u{E002}"
local MESSAGES: { [string]: string } = {
	AlreadyOwned = "You already own this.",
	UnknownOffer = "This offer is not for sale.",
	Soon = "Coming soon.",
	NoPrice = "Price unavailable, try again later.",
	TooFast = "One moment, then try again.",
	PromptFailed = "The purchase window could not open, try again.",
}

type Offer = {
	Kind: "Product" | "Pass",
	Name: string,
	Id: number,
	Title: string,
	Text: string?,
	Icon: string,
	Order: number,
	Price: (number | false)?, -- false when Roblox gave none, nil while loading
}

local function sorted(list: { Offer }): { Offer }
	table.sort(list, function(a, b)
		return a.Order < b.Order
	end)
	return list
end

local function coinPacks(): { Offer }
	local list: { Offer } = {}
	for name, pack in Monetization.CoinPacks do
		local notes = {}
		if pack.Badge then
			table.insert(notes, pack.Badge)
		end
		if pack.Bonus then
			table.insert(notes, pack.Bonus)
		end
		table.insert(
			list,
			{
				Kind = "Product",
				Name = name,
				Id = pack.Id,
				Title = `{pack.Coins} coins`,
				Text = if #notes > 0 then table.concat(notes, ", ") else nil,
				Icon = "Coin",
				Order = pack.Order,
			} :: Offer
		)
	end
	return sorted(list)
end

local function gamePasses(): { Offer }
	local list: { Offer } = {}
	for name, pass in Monetization.GamePasses do
		table.insert(
			list,
			{
				Kind = "Pass",
				Name = name,
				Id = pass.Id,
				Title = pass.Name,
				Text = pass.Description,
				Icon = "Star",
				Order = pass.Order,
			} :: Offer
		)
	end
	return sorted(list)
end

-- Asked on the client, once per offer, so players see their own localized price.
local function fetchPrice(offer: Offer)
	local ok, info = pcall(
		MarketplaceService.GetProductInfoAsync,
		MarketplaceService,
		offer.Id,
		if offer.Kind == "Pass" then Enum.InfoType.GamePass else Enum.InfoType.Product
	)
	offer.Price = if ok
			and type(info) == "table"
			and type(info.PriceInRobux) == "number"
		then info.PriceInRobux
		else false
end

return function(context: Types.Context): Types.Page
	local player = Players.LocalPlayer
	local packs, passes = coinPacks(), gamePasses()
	for _, list in { packs, passes } do
		for _, offer in list do
			if offer.Id ~= 0 then
				task.spawn(fetchPrice, offer)
			end
		end
	end

	local function prompt(offer: Offer)
		if offer.Id == 0 or not offer.Price then
			context.Notify(if offer.Id == 0 then MESSAGES.Soon else MESSAGES.NoPrice)
			return
		end
		context.Request(function()
			return Packets.PromptOffer:Fire(offer.Kind, offer.Name)
		end, function(ok: boolean, reason: any)
			return if ok then nil else MESSAGES[reason] or tostring(reason), nil
		end)
	end
	local function offerRow(offer: Offer): UI.RowProps
		local action: UI.ButtonProps
		if offer.Kind == "Pass" and player:GetAttribute(`Pass_{offer.Name}`) == true then
			action = { Text = "Owned", Variant = "Secondary", Enabled = false }
		else
			action = {
				Text = if offer.Id == 0 or offer.Price == false
					then "Soon"
					elseif offer.Price == nil then "..."
					else `{ROBUX} {offer.Price}`,
				Variant = if offer.Id ~= 0 and offer.Price then "Primary" else "Secondary",
				OnClick = function()
					prompt(offer)
				end,
			}
		end
		return {
			Name = `{offer.Kind}_{offer.Name}`,
			Icon = offer.Icon,
			Title = offer.Title,
			Text = offer.Text,
			Action = action,
		}
	end

	return {
		Name = "Robux",
		Menu = "Shop",
		Order = 2,
		Render = function(): { UI.RowProps }
			local rows: { UI.RowProps } = {}
			local function section(header: UI.RowProps, offers: { Offer })
				if #offers == 0 then
					return
				end
				table.insert(rows, header)
				for _, offer in offers do
					table.insert(rows, offerRow(offer))
				end
			end
			section({
				Name = "ProductsSection",
				Icon = "Coin",
				Title = "Coin packs",
				Text = "Robux, as often as you like",
			}, packs)
			section({
				Name = "PassesSection",
				Icon = "Star",
				Title = "Game passes",
				Text = "Robux, yours forever",
			}, passes)
			return rows
		end,
	}
end
