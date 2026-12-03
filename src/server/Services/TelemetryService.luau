--!strict

-- The one reporting module: all game code reports analytics here, never to AnalyticsService
-- directly (tests/telemetry.luau fails otherwise). Results: Creator Dashboard > Analytics.
-- Roblox records these only from published servers. In Studio every event is printed
-- as "[Analytics] ..." instead, so playtests can check that events fire at the right time.
local AnalyticsService = game:GetService("AnalyticsService")
-- feature: shop
local HttpService = game:GetService("HttpService")
-- end feature: shop
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packets = require(ReplicatedStorage.Packets)
local Trove = require(ReplicatedStorage.Packages.Trove)

-- First-session funnel. Steps are logged at most once per player per server. Moved, EquippedPet and
-- TutorialDone come from the first-minute tutorial (TutorialService); append, never renumber.
local ONBOARDING =
	{ "Joined", "FirstCoin", "OpenedShop", "FirstPurchase", "Moved", "EquippedPet", "TutorialDone" }
-- feature: shop
-- Recurring shop funnel: one session per shop opening.
local SHOP_STEPS = { "Opened", "Purchased" }
-- end feature: shop
local CURRENCY = "Coins"
-- Screens a client may report (UIController reports every screen it opens through the ScreenOpened
-- packet). Unknown names are dropped so clients cannot flood the dashboard with made-up values; add a
-- screen here when UIController gains one (tests/telemetry.luau checks they match).
local SCREENS = {
	"Hud",
	"Notifications",
	"Leaderboard",
	"Tutorial",
	"Shop",
	"Inventory",
	"Rewards",
	"Settings",
	"DailyReward",
	"Quests",
}
local NONE = "None"

-- Where a player is right now, sent as the departure point when the session ends.
type Session = { Started: number, Screen: string, Stage: string, Step: string }

local TelemetryService = { Name = "TelemetryService", Dependencies = { "DataService" } }
local services: { [string]: any } = {}
local sentOnboarding: { [Player]: { [number]: true } } = {}
-- feature: shop
local shopSessions: { [Player]: string } = {}
-- end feature: shop
local sessions: { [Player]: Session } = {}
local trove = Trove.new()
local studio = RunService:IsStudio()

local function send(label: string, call: () -> ...any)
	if studio then
		print(`[Analytics] {label}`)
		return
	end
	-- Analytics must never break gameplay: failures are only warned.
	local ok, problem = pcall(call)
	if not ok then
		warn(`[TelemetryService] {label} failed: {problem}`)
	end
end

function TelemetryService.Onboarding(_self: any, player: Player, stepName: string)
	local step = table.find(ONBOARDING, stepName)
	assert(step, `Unknown onboarding step {stepName}`)
	local sent = sentOnboarding[player]
	if not sent or sent[step] then
		return
	end
	sent[step] = true
	local session = sessions[player]
	if session then
		session.Step = stepName
	end
	send(`onboarding {step} {stepName}`, function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, stepName)
	end)
end

-- flow: "Source" (coins earned) or "Sink" (coins spent). amount is always positive.
function TelemetryService.Economy(
	_self: any,
	player: Player,
	flow: "Source" | "Sink",
	amount: number,
	transactionType: Enum.AnalyticsEconomyTransactionType,
	itemSku: string
)
	local data = services.DataService:GetData(player)
	local balance = if data then data.Cash else 0
	send(`economy {flow} {amount} {transactionType.Name} {itemSku} balance {balance}`, function()
		AnalyticsService:LogEconomyEvent(
			player,
			if flow == "Source"
				then Enum.AnalyticsEconomyFlowType.Source
				else Enum.AnalyticsEconomyFlowType.Sink,
			CURRENCY,
			math.abs(amount),
			balance,
			transactionType.Name,
			itemSku
		)
	end)
end

function TelemetryService.Custom(_self: any, player: Player, eventName: string, value: number?)
	send(`custom {eventName} {value or 1}`, function()
		AnalyticsService:LogCustomEvent(player, eventName, value or 1)
	end)
end

-- feature: errors
-- One grouped script error (ErrorReportService). side is "Server" or "Client"; key is short and
-- free of numbers so the dashboard groups occurrences of the same bug.
function TelemetryService.Error(_self: any, player: Player, side: string, key: string)
	send(`error {side} {key}`, function()
		AnalyticsService:LogCustomEvent(player, "ScriptError", 1, {
			[Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = side,
			[Enum.AnalyticsCustomFieldKeys.CustomField02.Name] = key,
		})
	end)
end
-- end feature: errors

-- feature: shop
-- Shop funnel step; "Opened" starts a new funnel session.
function TelemetryService.ShopStep(_self: any, player: Player, stepName: string, itemId: string?)
	local step = table.find(SHOP_STEPS, stepName)
	assert(step, `Unknown shop step {stepName}`)
	if step == 1 then
		shopSessions[player] = HttpService:GenerateGUID(false)
	end
	local session = shopSessions[player]
	if not session then
		return
	end
	local fields = if itemId then { Item = itemId } else nil
	send(`shop {step} {stepName}{if itemId then " " .. itemId else ""}`, function()
		AnalyticsService:LogFunnelStepEvent(player, "Shop", session, step, stepName, fields)
	end)
end
-- end feature: shop

local function field(index: number): string
	return (Enum.AnalyticsCustomFieldKeys :: any)[`CustomField0{index}`].Name
end

-- feature: daily
-- The daily reward was claimed; value = the streak day it paid.
function TelemetryService.DailyClaimed(_self: any, player: Player, streak: number)
	send(`daily claimed {streak}`, function()
		AnalyticsService:LogCustomEvent(player, "DailyClaimed", streak)
	end)
end
-- end feature: daily

-- feature: quests
-- A daily quest reached its goal; field 01 = its Config/Quests id (a fixed, short list).
function TelemetryService.QuestCompleted(_self: any, player: Player, questId: string)
	send(`quest completed {questId}`, function()
		AnalyticsService:LogCustomEvent(player, "QuestCompleted", 1, { [field(1)] = questId })
	end)
end

-- A completed daily quest's reward was claimed; field 01 = its id.
function TelemetryService.QuestClaimed(_self: any, player: Player, questId: string)
	send(`quest claimed {questId}`, function()
		AnalyticsService:LogCustomEvent(player, "QuestClaimed", 1, { [field(1)] = questId })
	end)
end
-- end feature: quests

local function sessionStart(player: Player)
	if sessions[player] then
		return
	end
	sessions[player] = { Started = os.time(), Screen = "Loading", Stage = NONE, Step = NONE }
	send("session start", function()
		AnalyticsService:LogCustomEvent(player, "SessionStart", 1)
	end)
end

-- SessionEnd: value = seconds played; fields = last screen, last stage, last onboarding step.
local function sessionEnd(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil
	local duration = math.max(0, os.time() - session.Started)
	send(`session end {duration} {session.Screen} {session.Stage} {session.Step}`, function()
		AnalyticsService:LogCustomEvent(player, "SessionEnd", duration, {
			[field(1)] = session.Screen,
			[field(2)] = session.Stage,
			[field(3)] = session.Step,
		})
	end)
end

-- A screen the player opened. Safe to call with a client-sent name: unknown names are ignored.
function TelemetryService.ScreenOpened(_self: any, player: Player, screen: string)
	local session = sessions[player]
	if not session or not table.find(SCREENS, screen) then
		return
	end
	session.Screen = screen
	send(`screen {screen}`, function()
		AnalyticsService:LogCustomEvent(player, "ScreenOpened", 1, { [field(1)] = screen })
	end)
end

-- feature: shop
-- One purchase of any kind, reported once when it is granted: an Item bought with coins (ShopService), a
-- developer Product (PurchaseService, per receipt) or a GamePass (GamePassService). value = the price paid.
function TelemetryService.Purchase(
	_self: any,
	player: Player,
	kind: "Item" | "Product" | "GamePass",
	sku: string,
	price: number
)
	local currency = if kind == "Item" then CURRENCY else "Robux"
	send(`purchase {kind} {sku} {price} {currency}`, function()
		local fields: { [string]: string } = {
			[field(1)] = kind,
			[field(2)] = sku,
			[field(3)] = currency,
		}
		AnalyticsService:LogCustomEvent(player, "Purchase", price, fields)
	end)
end
-- end feature: shop

-- feature: platformer
-- A stage (level, checkpoint) the player reached: progression path "Stage", level = its number.
function TelemetryService.StageReached(_self: any, player: Player, level: number, stageName: string?)
	local session = sessions[player]
	if not session then
		return
	end
	session.Stage = if stageName then `{level} {stageName}` else tostring(level)
	send(`stage {session.Stage}`, function()
		AnalyticsService:LogProgressionEvent(
			player,
			"Stage",
			Enum.AnalyticsProgressionType.Start,
			level,
			stageName
		)
	end)
end
-- end feature: platformer

function TelemetryService.Init(_self: any, registry: { [string]: any })
	services = registry
end

function TelemetryService.Start(_self: any)
	local dataService = services.DataService
	trove:Add(Players.PlayerAdded:Connect(sessionStart))
	trove:Add(Players.PlayerRemoving:Connect(sessionEnd))
	for _, player in Players:GetPlayers() do
		sessionStart(player)
	end
	-- PlayerLoaded/PlayerReleasing stay connected: DataService releases everyone after our Destroy and
	-- disconnects them itself (docs/architecture.md, Player data).
	dataService.PlayerLoaded:Connect(function(player: Player)
		sentOnboarding[player] = {}
		TelemetryService:Onboarding(player, "Joined")
	end)
	dataService.PlayerReleasing:Connect(function(player: Player)
		sentOnboarding[player] = nil
		-- feature: shop
		shopSessions[player] = nil
		-- end feature: shop
	end)
	trove:Add(Packets.ScreenOpened.OnServerEvent:Connect(function(player: Player, screen: string)
		TelemetryService:ScreenOpened(player, screen)
	end))
end

function TelemetryService.Destroy(_self: any)
	-- Shutdown: close every open session so its duration and departure point are not lost.
	for player in table.clone(sessions) do
		sessionEnd(player)
	end
	trove:Clean()
end

return TelemetryService
