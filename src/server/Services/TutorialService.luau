--!strict

-- The first-minute tutorial (Config/Tutorial, docs/features/tutorial.md): move, grab a coin, equip a pet, open
-- the shop. The server decides every step: it watches the character walk, hears the coin pickup (Coin.luau calls
-- Reached), sees one more pet follow (PetService saving Pets) and the ShopOpened packet. Each step is saved in
-- PlayerData.Tutorial and reported to the onboarding funnel once. Reward is paid once, with Rewarded, when the last
-- server-observed step is done (a Client step such as the ShopOpened packet never releases coins); the finish saves
-- Done, so a returning player never sees the tutorial again. The current step id (or "Done") is the TutorialStep
-- player attribute the Tutorial screen follows.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Packets = require(ReplicatedStorage.Packets)
local Tutorial = require(ReplicatedStorage.Config.Tutorial)
local TutorialSteps = require(ReplicatedStorage.Utils.TutorialSteps)
local Trove = require(ReplicatedStorage.Packages.Trove)

local TutorialService = {
	Name = "TutorialService",
	Dependencies = { "DataService", "NotificationService", "TelemetryService", "PetService" },
}

local ATTRIBUTE = "TutorialStep"
local DONE = TutorialSteps.Done
local PET_GIVEN = "PetGiven" -- PlayerData.Tutorial key: the step's pet was given (once per account)
local REWARDED = "Rewarded" -- PlayerData.Tutorial key: Reward was paid (once per account)
local MOVE = "Move"
local EQUIP = "EquipPet"
local POLL = 0.25 -- seconds between walk checks

type Walk = { Character: any, From: Vector3? }

local services: { [string]: any } = {}
local trove = Trove.new()
local walks: { [Player]: Walk } = {}
local following: { [Player]: number } = {}

-- Pays Reward once every server-observed step is done; returns true when coins went out now. Never yields.
local function reward(player: Player): boolean
	local dataService = services.DataService
	local data = dataService:GetData(player)
	local done = if data then data.Tutorial else nil
	if not done or done[DONE] or done[REWARDED] or not TutorialSteps.Earned(done, Tutorial.Steps) then
		return false
	end
	-- One-time grant: the coins and Rewarded in the same frame, no yield in between.
	local paid = Tutorial.Reward > 0 and dataService:AdjustCash(player, Tutorial.Reward)
	dataService:Set(player, { "Tutorial", REWARDED }, true)
	if paid then
		services.TelemetryService:Economy(
			player,
			"Source",
			Tutorial.Reward,
			Enum.AnalyticsEconomyTransactionType.Onboarding,
			"Tutorial"
		)
	end
	return paid
end

local function rewarded(player: Player, paid: boolean)
	if paid then
		services.NotificationService:Send(player, `Tutorial reward: +{Tutorial.Reward} coins`)
	end
end

local function finish(player: Player, paid: boolean)
	services.DataService:Set(player, { "Tutorial", DONE }, true)
	services.TelemetryService:Onboarding(player, "TutorialDone")
	services.NotificationService:Send(
		player,
		if paid then `Tutorial complete: +{Tutorial.Reward} coins` else "Tutorial complete"
	)
end

-- Publishes the current step and starts it: a walk watch for Move, the step's pet when nothing is left to equip.
local function publish(player: Player)
	local dataService = services.DataService
	local data = dataService:GetData(player)
	if not data then
		return
	end
	local done = data.Tutorial
	if not done[MOVE] and not done[DONE] then
		walks[player] = walks[player] or { Character = nil, From = nil }
	else
		walks[player] = nil
	end
	local current = TutorialSteps.Current(done, Tutorial.Steps)
	player:SetAttribute(ATTRIBUTE, if current then current.Id else DONE)
	if current and current.Pet and not done[PET_GIVEN] and TutorialSteps.NeedsPet(data.Pets) then
		-- Recorded in the same frame as the grant.
		dataService:Set(player, { "Tutorial", PET_GIVEN }, true)
		services.PetService:Grant(player, current.Pet)
	end
end

-- Never yields. Unknown or already done milestones do nothing.
function TutorialService.Reached(_self: any, player: Player, milestone: string)
	local dataService = services.DataService
	local data = dataService:GetData(player)
	local step = if data then TutorialSteps.Find(data.Tutorial, Tutorial.Steps, milestone) else nil
	if not step or not dataService:Set(player, { "Tutorial", step.Id }, true) then
		return
	end
	services.TelemetryService:Onboarding(player, step.Funnel)
	local paid = reward(player)
	local saved = dataService:GetData(player)
	if saved and TutorialSteps.Current(saved.Tutorial, Tutorial.Steps) == nil then
		finish(player, paid)
	else
		rewarded(player, paid)
	end
	publish(player)
end

-- Move: the character walked MoveDistance studs from where it stood when first seen (a respawn starts over).
local function checkWalks()
	for player, walk in table.clone(walks) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root then
			continue
		end
		local at = (root :: any).Position
		if walk.Character ~= character or not walk.From then
			walk.Character, walk.From = character, at
		elseif TutorialSteps.Walked(walk.From :: any, at) >= Tutorial.MoveDistance then
			TutorialService:Reached(player, MOVE)
		end
	end
end

local function loaded(player: Player)
	local data = services.DataService:GetData(player)
	if not data then
		return
	end
	following[player] = #data.Pets.Equipped
	-- A save from before Rewarded existed (or a reset mid-way) is settled on join.
	local paid = reward(player)
	if not data.Tutorial[DONE] and TutorialSteps.Current(data.Tutorial, Tutorial.Steps) == nil then
		finish(player, paid)
	else
		rewarded(player, paid)
	end
	publish(player)
end

local function changed(player: Player, path: { any }, value: any)
	if #path ~= 1 then
		return
	end
	if path[1] == "Pets" and type(value) == "table" and type(value.Equipped) == "table" then
		-- One more pet following than before: the player equipped one.
		local before = following[player]
		following[player] = #value.Equipped
		if before and #value.Equipped > before then
			TutorialService:Reached(player, EQUIP)
		end
	elseif path[1] == "Tutorial" and following[player] then
		-- The whole set was replaced (Studio /reset): start over from the first step.
		walks[player] = nil
		publish(player)
	end
end

function TutorialService.Init(_self: any, registry: { [string]: any })
	services = registry
end

function TutorialService.Start(_self: any)
	local dataService = services.DataService
	-- PlayerLoaded/PlayerReleasing stay connected: DataService releases everyone after our Destroy and
	-- disconnects them itself (docs/architecture.md, Player data).
	dataService.PlayerLoaded:Connect(loaded)
	dataService.PlayerReleasing:Connect(function(player: Player)
		walks[player] = nil
		following[player] = nil
	end)
	trove:Add(dataService.Changed:Connect(changed))
	local elapsed = 0
	trove:Add(RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed >= POLL then
			elapsed = 0
			checkWalks()
		end
	end) :: any)
	-- Trusts a client event (rate limited, once per account): it ticks a Client step, which never pays (reward).
	trove:Add(Packets.ShopOpened.OnServerEvent:Connect(function(player: Player)
		TutorialService:Reached(player, "OpenedShop")
	end) :: any)
	for _, player in Players:GetPlayers() do
		loaded(player)
	end
end

function TutorialService.Destroy(_self: any)
	trove:Clean()
	table.clear(walks)
	table.clear(following)
end

return TutorialService
