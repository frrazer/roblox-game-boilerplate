--!strict
-- The first-minute tutorial (docs/features/tutorial.md): the pure step rules, then TutorialService loaded for
-- real through the harness. A fresh player walks, grabs a coin, equips a pet (one is given when none is left to
-- equip) and opens the shop; each step reaches the onboarding funnel once, the reward is paid once at the last
-- server-observed step (never by the client-reported shop step), and a returning player (rejoin) never gets the
-- tutorial again, while one who left mid-way resumes where they were.
local H = require("../../lib/harness")
local PlayerData = require("../../lib/player-data")
local Tutorial = require("../../../src/shared/Features/Tutorial/Config")
local TutorialSteps = require("../../../src/shared/Features/Tutorial/Steps")

-- Pure rules.
local steps = {
	{ Id = "Move" },
	{ Id = "FirstCoin" },
	{ Id = "EquipPet" },
}
assert(TutorialSteps.Current({}, steps) == steps[1])
assert(TutorialSteps.Current({ Move = true }, steps) == steps[2])
assert(TutorialSteps.Current({ Move = true, EquipPet = true }, steps) == steps[2], "steps can be done early")
assert(TutorialSteps.Current({ Move = true, FirstCoin = true, EquipPet = true }, steps) == nil)
assert(TutorialSteps.Current({ Done = true }, steps) == nil, "a finished tutorial never comes back")
assert(TutorialSteps.Find({}, steps, "FirstCoin") == steps[2])
assert(TutorialSteps.Find({ FirstCoin = true }, steps, "FirstCoin") == nil)
assert(TutorialSteps.Find({}, steps, "Unknown") == nil)
assert(TutorialSteps.Find({ Done = true }, steps, "Move") == nil)
assert(
	TutorialSteps.Walked({ X = 0, Y = 5, Z = 0 }, { X = 3, Y = -40, Z = 4 }) == 5,
	"horizontal distance only"
)
assert(TutorialSteps.NeedsPet({ Owned = {}, Equipped = {} }))
assert(TutorialSteps.NeedsPet({ Owned = { Pup = 1 }, Equipped = { "Pup" } }))
assert(not TutorialSteps.NeedsPet({ Owned = { Pup = 2 }, Equipped = { "Pup" } }))
assert(not TutorialSteps.NeedsPet({ Owned = { Pup = 1, Cat = 1 }, Equipped = { "Pup" } }))
local withClient = { { Id = "Move" }, { Id = "Shop", Client = true } }
assert(not TutorialSteps.Earned({}, withClient))
assert(not TutorialSteps.Earned({ Shop = true }, withClient), "a client step alone never earns the reward")
assert(TutorialSteps.Earned({ Move = true }, withClient), "earned without the client step")

-- The shipped config: the four steps of the ticket in order, each with its funnel step, card text and icon.
local ids = {}
for _, step in Tutorial.Steps do
	table.insert(ids, step.Id)
	assert(step.Title ~= "" and step.Text ~= "" and step.Icon ~= "", `{step.Id} card`)
end
assert(table.concat(ids, ",") == "Move,FirstCoin,EquipPet,OpenedShop", table.concat(ids, ","))
assert(Tutorial.MoveDistance > 0 and Tutorial.Reward > 0)
-- Only the shop step is client-reported (the ShopOpened packet); every other step is observed by the server.
for _, step in Tutorial.Steps do
	assert((step.Client == true) == (step.Id == "OpenedShop"), `{step.Id} Client flag`)
end

-- Every funnel step is one TelemetryService knows (it throws on an unknown step).
do
	local telemetry = H.load("src/server/Services/TelemetryService.luau", {
		ReplicatedStorage = {
			Config = { Menus = {} },
			Packets = { ScreenOpened = { OnServerEvent = H.signal() } },
			Packages = { Trove = H.trove() },
		},
		RunService = {
			IsStudio = function()
				return true
			end,
		},
		Players = {
			PlayerAdded = H.signal(),
			PlayerRemoving = H.signal(),
			GetPlayers = function()
				return {}
			end,
		},
	}, { print = function() end })
	local dataService = H.dataService({ Cash = 0 })
	telemetry:Init({ DataService = dataService })
	telemetry:Start()
	local player = H.player()
	dataService.PlayerLoaded:Fire(player, {})
	for _, step in Tutorial.Steps do
		assert(
			pcall(telemetry.Onboarding, telemetry, player, step.Funnel),
			`funnel step {step.Funnel} unknown`
		)
	end
	assert(pcall(telemetry.Onboarding, telemetry, player, "TutorialDone"))
	telemetry:Destroy()
end

-- The service through the harness.
local function fakeTrove()
	local connections = {}
	return {
		new = function()
			return {
				Add = function(_self, connection)
					table.insert(connections, connection)
					return connection
				end,
				Clean = function()
					for _, connection in connections do
						connection:Disconnect()
					end
					table.clear(connections)
				end,
			}
		end,
	}
end

local function newData(): { [string]: any }
	local data = table.clone(PlayerData.Template) :: any
	data.Tutorial = {}
	data.Redeemed = {}
	-- The starter pet as PetService leaves it on a first join: owned and already following.
	data.Pets = { Owned = { Pup = 1 }, Equipped = { "Pup" } }
	return data
end

local function setup(data: { [string]: any })
	local heartbeat = H.signal()
	local shopOpened = H.signal()
	local players: { any } = {}
	local service = H.load("src/server/Features/Tutorial/TutorialService.luau", {
		ReplicatedStorage = {
			Features = {
				Shop = { Packets = { ShopOpened = { OnServerEvent = shopOpened } } },
				Tutorial = { Config = Tutorial, Steps = TutorialSteps },
			},
			Packages = { Trove = fakeTrove() },
		},
		RunService = { Heartbeat = heartbeat },
		Players = {
			GetPlayers = function()
				return players
			end,
		},
	})
	local dataService = H.dataService(data)
	local telemetry = H.spy()
	local notifications = H.spy()
	local pets = H.spy()
	pets.PlayerEquipped = H.signal()
	-- PetService:Grant adds one owned copy, as the real service does (never equips it).
	function pets.Grant(_self, player, id)
		table.insert(pets.Calls, { Method = "Grant", Args = { player, id } })
		local state = table.clone(data.Pets)
		state.Owned = table.clone(state.Owned)
		state.Owned[id] = (state.Owned[id] or 0) + 1
		dataService:Set(player, { "Pets" }, state)
		return true, "Ok"
	end
	service:Init({
		DataService = dataService,
		TelemetryService = telemetry,
		NotificationService = notifications,
		PetService = pets,
	})
	service:Start()
	local root = { Position = { X = 0, Y = 3, Z = 0 } }
	local character = {
		FindFirstChild = function(_self, name)
			return if name == "HumanoidRootPart" then root else nil
		end,
	}
	local player = H.player()
	player.Character = character
	return {
		Service = service,
		DataService = dataService,
		Telemetry = telemetry,
		Notifications = notifications,
		Pets = pets,
		Player = player,
		Players = players,
		Root = root,
		Heartbeat = heartbeat,
		ShopOpened = shopOpened,
		Join = function()
			table.insert(players, player)
			dataService.PlayerLoaded:Fire(player, data)
		end,
		Leave = function()
			dataService.PlayerReleasing:Fire(player, data)
			table.clear(players)
		end,
		Tick = function()
			heartbeat:Fire(1)
		end,
	}
end

local function calls(spy, method: string): { { any } }
	local found = {}
	for _, call in spy.Calls do
		if call.Method == method then
			table.insert(found, call.Args)
		end
	end
	return found
end

local function funnel(t): string
	local names = {}
	for _, args in calls(t.Telemetry, "Onboarding") do
		table.insert(names, args[2])
	end
	return table.concat(names, ",")
end

local function equip(t, data)
	local state = table.clone(data.Pets)
	state.Equipped = table.clone(state.Equipped)
	table.insert(state.Equipped, "Pup")
	t.DataService:Set(t.Player, { "Pets" }, state)
	t.Pets.PlayerEquipped:Fire(t.Player)
end

-- A fresh player plays it end to end.
local data = newData()
local t = setup(data)
t.Join()
assert(t.Player:GetAttribute("TutorialStep") == "Move", "a fresh player starts on Move")

-- Move: the server watches the character walk MoveDistance studs from where it stood (horizontally).
t.Tick()
t.Root.Position = { X = 0, Y = 30, Z = 0 }
t.Tick()
assert(t.Player:GetAttribute("TutorialStep") == "Move", "falling or jumping is not walking")
t.Root.Position = { X = Tutorial.MoveDistance - 1, Y = 3, Z = 0 }
t.Tick()
assert(t.Player:GetAttribute("TutorialStep") == "Move")
t.Root.Position = { X = Tutorial.MoveDistance, Y = 3, Z = 1 }
t.Tick()
assert(t.Player:GetAttribute("TutorialStep") == "FirstCoin", "walking finished Move")
assert(data.Tutorial.Move == true, "saved")

-- Collect: the coin pickup reports FirstCoin (Coin.luau). Unknown milestones (other systems) do nothing.
t.Service:Reached(t.Player, "ClaimedDaily")
t.Service:Reached(t.Player, "FirstCoin")
assert(data.Tutorial.FirstCoin == true)
assert(t.Player:GetAttribute("TutorialStep") == "EquipPet")
-- Every owned Pup already follows: the tutorial gives one more to equip, once, recorded with the grant.
assert(#calls(t.Pets, "Grant") == 1 and calls(t.Pets, "Grant")[1][2] == Tutorial.Steps[3].Pet)
assert(data.Tutorial.PetGiven == true and data.Pets.Owned.Pup == 2)
assert(data.Cash == 0, "no coins before the finish")

-- Equip: one more pet following (PetService saves Pets) finishes the step; an unequip does not.
local state = table.clone(data.Pets)
state.Equipped = {}
t.DataService:Set(t.Player, { "Pets" }, state)
assert(t.Player:GetAttribute("TutorialStep") == "EquipPet", "an unequip is not an equip")
equip(t, data)
equip(t, data)
assert(data.Tutorial.EquipPet == true)
assert(t.Player:GetAttribute("TutorialStep") == "OpenedShop")
assert(#calls(t.Pets, "Grant") == 1, "the pet is given once")
-- EquipPet was the last server-observed step: the reward is paid now, recorded with Rewarded in the same frame.
assert(
	data.Cash == Tutorial.Reward and data.Tutorial.Rewarded == true,
	"paid at the last server-observed step"
)
assert(data.Tutorial.Done == nil)
assert(#calls(t.Notifications, "Send") == 1)

-- Open the shop (the ShopOpened packet, client-reported), then the finish: Done, funnel, notification, no coins.
t.ShopOpened:Fire(t.Player)
assert(t.Player:GetAttribute("TutorialStep") == "Done")
assert(data.Tutorial.Done == true and data.Cash == Tutorial.Reward, "the client step pays nothing")
assert(
	funnel(t) == "Moved,FirstCoin,EquippedPet,OpenedShop,TutorialDone",
	`funnel in tutorial order: {funnel(t)}`
)
local economy = calls(t.Telemetry, "Economy")
assert(#economy == 1 and economy[1][2] == "Source" and economy[1][3] == Tutorial.Reward)
assert(economy[1][4] == "AnalyticsEconomyTransactionType.Onboarding" and economy[1][5] == "Tutorial")
assert(#calls(t.Notifications, "Send") == 2)
t.ShopOpened:Fire(t.Player)
t.Service:Reached(t.Player, "FirstCoin")
assert(data.Cash == Tutorial.Reward and #calls(t.Telemetry, "Economy") == 1, "the finish pays once")
assert(PlayerData.Validate(data), "the saved tutorial set stays valid player data")
t.Service:Destroy()

-- A returning player (rejoin with the saved data): straight to Done, no pet, no reward, no funnel steps.
do
	local again = setup(data)
	again.Join()
	assert(again.Player:GetAttribute("TutorialStep") == "Done", "a returning player never sees it again")
	again.Root.Position = { X = 100, Y = 3, Z = 100 }
	again.Tick()
	again.Tick()
	equip(again, data)
	again.ShopOpened:Fire(again.Player)
	assert(#again.Telemetry.Calls == 0 and #again.Pets.Calls == 0 and data.Cash == Tutorial.Reward)
	again.Service:Destroy()
end

-- Leaving mid-way and rejoining resumes at the step reached; the pet is not given twice.
do
	local partial = newData()
	local first = setup(partial)
	first.Join()
	first.Service:Reached(first.Player, "Move")
	first.Service:Reached(first.Player, "FirstCoin")
	assert(partial.Pets.Owned.Pup == 2)
	first.Leave()
	first.Service:Destroy()
	local second = setup(partial)
	second.Join()
	assert(second.Player:GetAttribute("TutorialStep") == "EquipPet", "resumes where the player left")
	assert(#second.Pets.Calls == 0, "the pet is given once per account")
	second.Service:Destroy()
end

-- Steps done early count; the Studio /reset (Tutorial set to {}) starts it over.
do
	local early = newData()
	local e = setup(early)
	e.Join()
	e.ShopOpened:Fire(e.Player)
	assert(early.Tutorial.OpenedShop == true and e.Player:GetAttribute("TutorialStep") == "Move")
	assert(early.Cash == 0 and #calls(e.Telemetry, "Economy") == 0, "a client report pays nothing")
	e.DataService:Set(e.Player, { "Tutorial" }, {})
	assert(e.Player:GetAttribute("TutorialStep") == "Move")
	e.Service:Reached(e.Player, "Move")
	assert(early.Tutorial.Move == true and early.Tutorial.OpenedShop == nil)
	e.Service:Destroy()
end

-- The shop opened first: the reward waits for the last server-observed step, then the finish comes with it.
do
	local early = newData()
	local e = setup(early)
	e.Join()
	e.ShopOpened:Fire(e.Player)
	e.Service:Reached(e.Player, "Move")
	e.Service:Reached(e.Player, "FirstCoin")
	assert(early.Cash == 0)
	equip(e, early)
	assert(early.Cash == Tutorial.Reward and early.Tutorial.Done == true and early.Tutorial.Rewarded == true)
	local sent = calls(e.Notifications, "Send")
	assert(#sent == 1 and sent[1][2] == `Tutorial complete: +{Tutorial.Reward} coins`, "one finish message")
	e.Service:Destroy()
end

-- A save from before Rewarded: every server step done, shop not opened, never paid. Settled once on join.
do
	local old = newData()
	old.Tutorial = { Move = true, FirstCoin = true, EquipPet = true, PetGiven = true }
	local o = setup(old)
	o.Join()
	assert(old.Cash == Tutorial.Reward and old.Tutorial.Rewarded == true)
	assert(o.Player:GetAttribute("TutorialStep") == "OpenedShop")
	o.Service:Destroy()
	local again = setup(old)
	again.Join()
	assert(old.Cash == Tutorial.Reward, "paid once")
	again.Service:Destroy()
	-- An old finished save (Done, no Rewarded) is never paid again.
	local finished = newData()
	finished.Tutorial = { Done = true }
	local f = setup(finished)
	f.Join()
	assert(finished.Cash == 0 and #f.Telemetry.Calls == 0)
	f.Service:Destroy()
end

print(
	"PASS tutorial: steps in order (early ones count), walk detection, pet given once, funnel, reward once at the last server-observed step (never a client report), rejoin never shows it again, resume mid-way, old saves, /reset"
)
return true
