--!strict

-- Placeholder items for the starter shop. Replace with the game's real catalog.
-- Prices are in Cash; the server is the only place a purchase is decided.
-- Icon: an "rbxassetid://..." image (art sources and ids in assets/source/ui/icons).
-- Effect: applied by InventoryService while the item is equipped.
-- Random: true for paid random rewards; hidden and refused where PolicyService restricts them.
export type Rarity = "Common" | "Rare" | "Epic" | "Legendary"
export type Item = {
	Id: string,
	Name: string,
	Price: number,
	Order: number,
	Icon: string,
	Rarity: Rarity,
	Effect: { WalkSpeed: number? }?,
	Random: boolean?,
}

local items: { Item } = {
	{
		Id = "RedHat",
		Name = "Red Hat",
		Price = 3,
		Order = 1,
		Icon = "rbxassetid://119191149866081",
		Rarity = "Common",
	},
	{
		Id = "SpeedBoots",
		Name = "Speed Boots",
		Price = 10,
		Order = 2,
		Icon = "rbxassetid://129007739281494",
		Rarity = "Rare",
		Effect = { WalkSpeed = 24 },
	},
	{
		Id = "MagicWand",
		Name = "Magic Wand",
		Price = 25,
		Order = 3,
		Icon = "rbxassetid://75142551891024",
		Rarity = "Epic",
	},
	{
		Id = "GoldenCrown",
		Name = "Golden Crown",
		Price = 50,
		Order = 4,
		Icon = "rbxassetid://131527934653315",
		Rarity = "Legendary",
	},
}

local byId: { [string]: Item } = {}
for _, item in items do
	assert(byId[item.Id] == nil, `Duplicate shop item {item.Id}`)
	byId[item.Id] = table.freeze(item)
end

return table.freeze({
	Items = table.freeze(items),
	ById = table.freeze(byId),
})
