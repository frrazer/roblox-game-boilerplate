--!strict

-- The one reporting module: all game code reports analytics here, never to AnalyticsService
-- directly (tests/telemetry.luau fails otherwise). Results: Creator Dashboard > Analytics.
-- Roblox records these only from published servers. In Studio every event is printed
-- as "[Analytics] ..." instead, so playtests can check that events fire at the right time.
local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Menus = require(ReplicatedStorage.Config.Menus)
local Packets = require(ReplicatedStorage.Packets)
local Trove = require(ReplicatedStorage.Packages.Trove)

-- First-session funnel. Steps are logged at most once per player per server. Moved, EquippedPet and
-- TutorialDone come from the first-minute tutorial (TutorialService); append, never renumber.
local ONBOARDING =
	{ "Joined", "FirstCoin", "OpenedShop", "FirstPurchase", "Moved", "EquippedPet", "TutorialDone" }
local CURRENCY = "Coins"
-- Screens a client may report (UIController sends each one it opens through the ScreenOpened packet): the Hud and
-- the menus. Unknown names are dropped so clients cannot flood the dashboard with made-up values.
local SCREENS = { Hud = true }
for _, menu in Menus do
	SCREENS[menu.Name] = true
end
local NONE = "None"

-- Where a player is right now, sent as the departure point when the session ends.
type Session = { Started: number, Screen: string, Stage: string, Step: string }

local TelemetryService = { Name = "TelemetryService", Dependencies = { "DataService" } }
local services: { [string]: any } = {}
local sentOnboarding: { [Player]: { [number]: true } } = {}
-- Each player's open session per recurring funnel.
local funnels: { [Player]: { [string]: string } } = {}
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

local function field(index: number): string
	return (Enum.AnalyticsCustomFieldKeys :: any)[`CustomField0{index}`].Name
end

-- A feature's own event: a value and up to three custom fields. Fields come from short, fixed lists (ids, kinds),
-- never from free text, so the dashboard can group them.
function TelemetryService.Custom(_self: any, player: Player, eventName: string, value: number?, ...: string)
	local values = { ... }
	local fields: { [string]: string } = {}
	for index, text in values do
		fields[field(index)] = text
	end
	send(table.concat({ eventName, tostring(value or 1), table.unpack(values) }, " "), function()
		AnalyticsService:LogCustomEvent(player, eventName, value or 1, fields)
	end)
end

-- A recurring funnel's step ("Shop": 1 Opened, 2 Purchased). Step 1 starts a new session; later steps without one
-- are dropped.
function TelemetryService.Funnel(
	_self: any,
	player: Player,
	funnel: string,
	step: number,
	stepName: string,
	item: string?
)
	local open = funnels[player] or {}
	funnels[player] = open
	if step == 1 then
		open[funnel] = HttpService:GenerateGUID(false)
	end
	local session = open[funnel]
	if not session then
		return
	end
	local fields = if item then { Item = item } else nil
	send(`funnel {funnel} {step} {stepName}{if item then " " .. item else ""}`, function()
		AnalyticsService:LogFunnelStepEvent(player, funnel, session, step, stepName, fields)
	end)
end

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
	if not session or not SCREENS[screen] then
		return
	end
	session.Screen = screen
	send(`screen {screen}`, function()
		AnalyticsService:LogCustomEvent(player, "ScreenOpened", 1, { [field(1)] = screen })
	end)
end

-- One purchase of any kind, reported once when it is granted: an Item bought with coins (ShopService), a
-- developer Product (PurchaseService, per receipt) or a GamePass (GamePassService). value = the price paid.
function TelemetryService.Purchase(
	self: any,
	player: Player,
	kind: "Item" | "Product" | "GamePass",
	sku: string,
	price: number
)
	self:Custom(player, "Purchase", price, kind, sku, if kind == "Item" then CURRENCY else "Robux")
end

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
		funnels[player] = nil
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
