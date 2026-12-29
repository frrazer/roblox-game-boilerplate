--!strict

-- The first-minute tutorial (docs/features/tutorial.md): the steps a new player is walked through, in order.
-- TutorialService (server) decides when each step is done and saves it in PlayerData.Tutorial; the Tutorial
-- screen shows the current step's card and points at its key.
export type Step = {
	Id: string, -- saved once done (PlayerData.Tutorial); the milestone systems report. Never rename one.
	Funnel: string, -- the TelemetryService onboarding step it reports (append new names there, never renumber)
	Title: string,
	Text: string, -- the hint under the title (mouse and keyboard)
	TouchText: string?, -- the hint on touch screens, when it differs
	Icon: string, -- a UI Theme.Icon name
	Target: string?, -- the Hud key the pointer points at
	-- While this screen is open, the pointer points at its first shown key named Key whose label reads Text.
	Inside: { Screen: string, Key: string, Text: string }?,
	Pet: string?, -- a Pets/Config id given once when the step starts and the player has no pet left to equip
	-- Done on a client report (a UI event the server cannot see). Such a step never gates or pays the Reward:
	-- the coins go out at the last server-observed step.
	Client: boolean?,
}

export type Config = {
	Steps: { Step },
	MoveDistance: number, -- studs walked (horizontally) from where the character stood
	Reward: number, -- coins paid once when every server-observed (non-Client) step is done
}

local function step(value: Step): Step
	return table.freeze(value)
end

return table.freeze({
	MoveDistance = 8,
	Reward = 25,
	Steps = table.freeze({
		step({
			Id = "Move",
			Funnel = "Moved",
			Title = "Move",
			Text = "Walk with W A S D",
			TouchText = "Drag the stick",
			Icon = "Star",
		}),
		step({
			Id = "FirstCoin",
			Funnel = "FirstCoin",
			Title = "Grab a coin",
			Text = "Follow the beam",
			Icon = "Coin",
		}),
		step({
			Id = "EquipPet",
			Funnel = "EquippedPet",
			Title = "Equip your Pup",
			Text = "Items, then Equip",
			Icon = "Inventory",
			Target = "InventoryButton",
			Inside = { Screen = "Inventory", Key = "Action", Text = "Equip" },
			Pet = "Pup",
		}),
		step({
			Id = "OpenedShop",
			Funnel = "OpenedShop",
			Title = "Open the Shop",
			Text = "Tap the Shop key",
			Icon = "Shop",
			Target = "ShopButton",
			Client = true, -- the ShopOpened packet
		}),
	}),
}) :: Config
