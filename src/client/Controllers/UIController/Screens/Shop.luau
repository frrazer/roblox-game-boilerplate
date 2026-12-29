--!strict

-- The shop, built only from kit components (docs/design-system.md, docs/features/shop.md): a Gold Shell whose
-- body holds one section per kind of offer, each a header Row followed by one Row per offer.
--   Deal: today's discounted coin item (Utils/DailyDeal) with its real time left (the UTC day).
--   Items: coin items from Config/ShopCatalog; "Need N" when short, Owned once bought.
--   Coin packs: developer products, Game passes: permanent perks (Config/Monetization, Robux).
-- Robux prices come from Roblox at runtime; a placeholder id (0) or a missing price shows "Soon" and never
-- prompts. The server decides every purchase: coin buys go through BuyItem, Robux prompts through PromptOffer.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DailyDeal = require(ReplicatedStorage.Utils.DailyDeal)
local GameConfig = require(ReplicatedStorage.Config.GameConfig)
local Packets = require(ReplicatedStorage.Packets)
local ShopCatalog = require(ReplicatedStorage.Config.ShopCatalog)
local Trove = require(ReplicatedStorage.Packages.Trove)
local UI = require(script.Parent.Parent.Parent.Parent:WaitForChild("UI"))
local Types = require(script.Parent.Parent.Types)
-- feature: robux
local MarketplaceService = game:GetService("MarketplaceService")
local Monetization = require(ReplicatedStorage.Config.Monetization)
-- end feature: robux

local MESSAGES: { [string]: string } = {
	Ok = "Purchased!",
	NotEnoughCash = "Not enough coins.",
	AlreadyOwned = "You already own this.",
	PriceChanged = "The price changed. Check it and try again.",
	UnknownItem = "This item is not for sale.",
	UnknownOffer = "This offer is not for sale.",
	NotLoaded = "Still loading, try again.",
	Unavailable = "This offer is not available in your region.",
	Soon = "Coming soon.",
	TooFast = "One moment, then try again.",
	PromptFailed = "The purchase window could not open, try again.",
}

local function clock(seconds: number): string
	return string.format("%02d:%02d:%02d", seconds // 3600, seconds % 3600 // 60, seconds % 60)
end

-- feature: robux
local ROBUX = "\u{E002}"
local NO_PRICE = "Price unavailable, try again later."

type Kind = "Product" | "Pass"
type Offer =
	{ Kind: Kind, Name: string, Id: number, Title: string, Text: string?, Icon: string, Order: number }

-- The Robux offers of one Monetization list, in Order.
local function offers(kind: Kind): { Offer }
	local list: { Offer } = {}
	if kind == "Product" then
		for name, pack in Monetization.CoinPacks do
			local notes = {}
			if pack.Badge then
				table.insert(notes, pack.Badge)
			end
			if pack.Bonus then
				table.insert(notes, pack.Bonus)
			end
			table.insert(list, {
				Kind = kind,
				Name = name,
				Id = pack.Id,
				Title = `{pack.Coins} coins`,
				Text = if #notes > 0 then table.concat(notes, ", ") else nil,
				Icon = "Coin",
				Order = pack.Order,
			})
		end
	else
		for name, pass in Monetization.GamePasses do
			table.insert(list, {
				Kind = kind,
				Name = name,
				Id = pass.Id,
				Title = pass.Name,
				Text = pass.Description,
				Icon = "Star",
				Order = pass.Order,
			})
		end
	end
	table.sort(list, function(a, b)
		return a.Order < b.Order
	end)
	return list
end
-- end feature: robux

local Shop = {}

function Shop.new(context: Types.Context, gui: ScreenGui): Types.Screen
	local trove = Trove.new()
	local controllers = context.Controllers
	local data = controllers.DataController
	local player = Players.LocalPlayer
	local shell = trove:Add(UI.Shell.new({
		Gui = gui,
		Title = "Shop",
		Icon = "Shop",
		Colour = "Gold",
		OnClose = function()
			controllers.SoundController:PlaySfx("Click")
			context.Close("Shop")
		end,
	}))

	local busy = false
	local timerThread: thread? = nil
	-- Re-renders every row's button from current data; rebuilt with the body.
	local refreshers: { () -> () } = {}
	local dealRow: UI.Row? = nil
	local order = 0

	local function today(): number
		return DailyDeal.Today(workspace:GetServerTimeNow())
	end
	local function priceOf(item: ShopCatalog.Item): number
		return DailyDeal.Price(item, today(), ShopCatalog.Items, GameConfig.ShopDealDiscount)
	end
	local function cash(): number
		local value = data:Get({ "Cash" })
		return if type(value) == "number" then value else 0
	end
	local function owns(itemId: string): boolean
		return data:Get({ "Inventory", itemId }) == true
	end
	local function refreshAll()
		for _, refresh in refreshers do
			refresh()
		end
	end
	local function nextOrder(): number
		order += 1
		return order
	end
	local function section(name: string, icon: string, title: string, text: string)
		shell:Add(
			UI.Row.new({ Name = name, Icon = icon, Title = title, Text = text, LayoutOrder = nextOrder() })
		)
	end

	-- Coin items ------------------------------------------------------------
	local function buyItem(item: ShopCatalog.Item)
		if busy then
			return
		end
		if owns(item.Id) then
			context.Notify(MESSAGES.AlreadyOwned)
			return
		end
		local price = priceOf(item)
		local missing = price - cash()
		if missing > 0 then
			controllers.SoundController:PlaySfx("Error")
			context.Notify(`You need {missing} more coins.`)
			return
		end
		busy = true
		controllers.SoundController:PlaySfx("Click")
		task.spawn(function()
			local ok, reason = Packets.BuyItem:Fire(item.Id, price)
			busy = false
			controllers.SoundController:PlaySfx(if ok == true then "Purchase" else "Error")
			context.Notify(
				if ok == nil then "No answer, try again." else MESSAGES[reason] or tostring(reason)
			)
		end)
	end
	local function itemAction(item: ShopCatalog.Item): UI.ButtonProps
		local onClick = function()
			buyItem(item)
		end
		if owns(item.Id) then
			return {
				Text = "Owned",
				Icon = "Check",
				Variant = "Secondary",
				Enabled = false,
				OnClick = onClick,
			}
		end
		local price = priceOf(item)
		local missing = price - cash()
		if missing > 0 then
			return {
				Text = `Need {missing}`,
				Icon = "Coin",
				Variant = "Danger",
				Enabled = true,
				OnClick = onClick,
			}
		end
		return { Text = tostring(price), Icon = "Coin", Variant = "Gold", Enabled = true, OnClick = onClick }
	end
	local function itemRow(name: string, item: ShopCatalog.Item, title: string, text: string)
		local row = UI.Row.new({
			Name = name,
			Icon = "Star",
			Title = title,
			Text = text,
			Action = itemAction(item),
			LayoutOrder = nextOrder(),
		})
		shell:Add(row)
		table.insert(refreshers, function()
			row:Update({ Action = itemAction(item) })
		end)
		return row
	end

	-- feature: robux
	-- Robux offers ----------------------------------------------------------
	-- Robux prices by offer key, fetched once per offer: a number, false when Roblox gave none, nil while loading.
	local prices: { [string]: number | false } = {}
	local function ownsPass(name: string): boolean
		return player:GetAttribute(`Pass_{name}`) == true
	end
	local function key(offer: Offer): string
		return `{offer.Kind}_{offer.Name}`
	end
	local function prompt(offer: Offer)
		if offer.Kind == "Pass" and ownsPass(offer.Name) then
			context.Notify(MESSAGES.AlreadyOwned)
			return
		end
		local price = prices[key(offer)]
		if offer.Id == 0 or price == nil or price == false then
			context.Notify(if offer.Id == 0 then MESSAGES.Soon else NO_PRICE)
			return
		end
		controllers.SoundController:PlaySfx("Click")
		task.spawn(function()
			local ok, reason = Packets.PromptOffer:Fire(offer.Kind, offer.Name)
			if ok ~= true then
				controllers.SoundController:PlaySfx("Error")
				context.Notify(
					if ok == nil then "No answer, try again." else MESSAGES[reason] or tostring(reason)
				)
			end
		end)
	end
	local function offerAction(offer: Offer): UI.ButtonProps
		local onClick = function()
			prompt(offer)
		end
		if offer.Kind == "Pass" and ownsPass(offer.Name) then
			return { Text = "Owned", Variant = "Secondary", Enabled = false, OnClick = onClick }
		end
		local price = prices[key(offer)]
		if offer.Id == 0 or price == false then
			return { Text = "Soon", Variant = "Secondary", Enabled = true, OnClick = onClick }
		elseif price == nil then
			return { Text = "...", Variant = "Secondary", Enabled = true, OnClick = onClick }
		end
		return { Text = `{ROBUX} {price}`, Variant = "Primary", Enabled = true, OnClick = onClick }
	end
	local function offerRow(offer: Offer)
		local row = UI.Row.new({
			Name = key(offer),
			Icon = offer.Icon,
			Title = offer.Title,
			Text = offer.Text,
			Action = offerAction(offer),
			LayoutOrder = nextOrder(),
		})
		shell:Add(row)
		table.insert(refreshers, function()
			row:Update({ Action = offerAction(offer) })
		end)
		if offer.Id ~= 0 and prices[key(offer)] == nil then
			-- Fetched on the client so the player sees their own localized price.
			trove:Add(task.spawn(function()
				local ok, info = pcall(
					MarketplaceService.GetProductInfoAsync,
					MarketplaceService,
					offer.Id,
					if offer.Kind == "Pass" then Enum.InfoType.GamePass else Enum.InfoType.Product
				)
				prices[key(offer)] = if ok
						and type(info) == "table"
						and type(info.PriceInRobux) == "number"
					then info.PriceInRobux
					else false
				-- The body may have been rebuilt meanwhile: refresh whatever rows are current.
				refreshAll()
			end))
		end
	end
	-- end feature: robux

	-- Body ------------------------------------------------------------------
	local function randomAllowed(): boolean
		return player:GetAttribute("PolicyLoaded") == true
			and player:GetAttribute("PaidRandomItemsRestricted") ~= true
	end
	local function dealText(): string
		local left = clock(DailyDeal.SecondsLeft(workspace:GetServerTimeNow()))
		return `-{math.round(GameConfig.ShopDealDiscount * 100)}% today, {left} left`
	end
	local function build()
		shell:Clear()
		table.clear(refreshers)
		order = 0
		dealRow = nil
		local dealItem = ShopCatalog.ById[DailyDeal.ItemId(today(), ShopCatalog.Items) or ""]
		if dealItem and (not dealItem.Random or randomAllowed()) then
			section("DealSection", "Clock", "Deal of the day", "A new deal every day at 00:00 UTC")
			dealRow = itemRow("Deal", dealItem, dealItem.Name, dealText())
		end
		section("ItemsSection", "Shop", "Items", "Bought with coins")
		for _, item in ShopCatalog.Items do
			-- Paid random offers stay hidden until ComplianceService says they are allowed here.
			if not item.Random or randomAllowed() then
				itemRow(`Item_{item.Id}`, item, item.Name, item.Rarity)
			end
		end
		-- feature: robux
		section("ProductsSection", "Coin", "Coin packs", "Robux, as often as you like")
		for _, offer in offers("Product") do
			offerRow(offer)
		end
		section("PassesSection", "Star", "Game passes", "Robux, yours forever")
		for _, offer in offers("Pass") do
			offerRow(offer)
		end
		-- end feature: robux
	end
	build()
	trove:Connect(player:GetAttributeChangedSignal("PaidRandomItemsRestricted"), build)
	trove:Connect(player:GetAttributeChangedSignal("PolicyLoaded"), build)
	-- feature: robux
	for name in Monetization.GamePasses do
		trove:Connect(player:GetAttributeChangedSignal(`Pass_{name}`), refreshAll)
	end
	-- end feature: robux
	trove:Add(data:Observe({ "Cash" }, refreshAll))
	trove:Add(data:Observe({ "Inventory" }, refreshAll))

	local function stopTimer()
		if timerThread then
			task.cancel(timerThread)
			timerThread = nil
		end
	end
	trove:Add(stopTimer)

	return {
		Modal = true,
		StartsOpen = false,
		Open = function(_self: Types.Screen)
			refreshAll()
			shell:Open()
			Packets.ShopOpened:Fire()
			stopTimer()
			timerThread = task.spawn(function()
				local day = today()
				while true do
					if today() ~= day then
						day = today()
						build()
					elseif dealRow then
						dealRow:Update({ Text = dealText() })
					end
					task.wait(1)
				end
			end)
		end,
		Close = function(_self: Types.Screen)
			stopTimer()
			shell:Close()
		end,
		Destroy = function(_self: Types.Screen)
			trove:Destroy()
		end,
	}
end

return Shop
