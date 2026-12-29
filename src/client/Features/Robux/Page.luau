--!strict

-- Robux offers in the Shop menu: a tab of coin packs (developer products) and one of game passes, from
-- Features/Robux/Monetization.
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
	Note: string?,
	Tag: string?, -- "+10%"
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
		table.insert(
			list,
			{
				Kind = "Product",
				Name = name,
				Id = pack.Id,
				Title = `{pack.Coins} coins`,
				Note = pack.Badge,
				Tag = pack.Bonus,
				Icon = pack.Icon,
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
				Note = pass.Description,
				Icon = pass.Icon,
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

return function(context: Types.Context): { Types.Page }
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
			context.Notify(if offer.Id == 0 then MESSAGES.Soon else MESSAGES.NoPrice, "Info")
			return
		end
		context.Request(function()
			return Packets.PromptOffer:Fire(offer.Kind, offer.Name)
		end, function(ok: boolean, reason: any)
			return if ok then nil else MESSAGES[reason] or tostring(reason), nil
		end)
	end
	local function offerCard(offer: Offer, rank: number, last: number): UI.CardProps
		local owned = offer.Kind == "Pass" and player:GetAttribute(`Pass_{offer.Name}`) == true
		local price = if owned
			then "Owned"
			elseif offer.Id == 0 or offer.Price == false then "Soon"
			elseif offer.Price == nil then "..."
			else `{ROBUX} {offer.Price}`
		return {
			Name = `{offer.Kind}_{offer.Name}`,
			Icon = offer.Icon,
			-- The most generous offer, the last, is the big one.
			Tone = if rank == last then "Legendary" elseif rank == 1 then "Rare" else "Epic",
			Hero = rank == last,
			Selected = rank == last,
			Ribbon = if rank == last and last > 1 then "Best value" else nil,
			Title = offer.Title,
			Text = price,
			Tag = offer.Tag,
			Mark = if owned then "Equipped" else nil,
			Note = offer.Note,
			Action = {
				Name = "Buy",
				Text = price,
				Enabled = not owned,
				Variant = if offer.Id ~= 0 and offer.Price then "Primary" else "Secondary",
				OnClick = function()
					prompt(offer)
				end,
			},
		}
	end
	local function page(tab: string, icon: string, order: number, offers: { Offer }): Types.Page
		return {
			Name = `Robux{tab}`,
			Menu = "Shop",
			Tab = tab,
			Icon = icon,
			Order = order,
			Cards = function(): { UI.CardProps }
				local cards: { UI.CardProps } = {}
				for rank, offer in offers do
					table.insert(cards, offerCard(offer, rank, #offers))
				end
				return cards
			end,
		}
	end

	-- A game that sells none of one kind has no tab for it.
	local pages: { Types.Page } = {}
	if #packs > 0 then
		table.insert(pages, page("Coins", "Coins", 2, packs))
	end
	if #passes > 0 then
		table.insert(pages, page("Passes", "Star", 3, passes))
	end
	return pages
end
