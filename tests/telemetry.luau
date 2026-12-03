--!strict
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local H = require("./lib/harness")
local trove = H.trove()

local function signal()
	local callbacks = {}
	return {
		Connect = function(_self, callback)
			table.insert(callbacks, callback)
			return { Disconnect = function() end }
		end,
		Fire = function(_self, ...)
			for _, callback in callbacks do
				callback(...)
			end
		end,
	}
end

local clock = { Now = 1000 }
local playersService = { PlayerAdded = signal(), PlayerRemoving = signal() }
function playersService.GetPlayers()
	return {}
end

local function load(studio: boolean, failing: boolean?)
	playersService.PlayerAdded = signal()
	playersService.PlayerRemoving = signal()
	local calls, printed, warned = {}, {}, {}
	local guid = 0
	local analytics = setmetatable({}, {
		__index = function(_self, method)
			return function(_analytics, ...)
				if failing then
					error("throttled")
				end
				table.insert(calls, { method, ... })
			end
		end,
	})
	local services = {
		AnalyticsService = analytics,
		HttpService = {
			GenerateGUID = function()
				guid += 1
				return `guid{guid}`
			end,
		},
		RunService = {
			IsStudio = function()
				return studio
			end,
		},
		ReplicatedStorage = { Packages = { Trove = trove } },
		Players = playersService,
	}
	local shopOpened = { OnServerEvent = signal() }
	local screenOpened = { OnServerEvent = signal() }
	local service = luau.load(fs.readFile("src/server/Services/TelemetryService.luau"), {
		environment = {
			game = {
				GetService = function(_self, name)
					return services[name]
				end,
			},
			require = function(module)
				return if module == trove
					then trove
					else { ShopOpened = shopOpened, ScreenOpened = screenOpened }
			end,
			Enum = {
				AnalyticsEconomyFlowType = { Source = "Source", Sink = "Sink" },
				AnalyticsCustomFieldKeys = {
					CustomField01 = { Name = "CustomField01" },
					CustomField02 = { Name = "CustomField02" },
					CustomField03 = { Name = "CustomField03" },
				},
				AnalyticsProgressionType = { Start = "Start" },
			},
			os = setmetatable({
				time = function()
					return clock.Now
				end,
			}, { __index = os }),
			print = function(text)
				table.insert(printed, text)
			end,
			warn = function(text)
				table.insert(warned, text)
			end,
		},
	})()
	local data = H.dataService({ Cash = 7 })
	service:Init({ DataService = data })
	service:Start()
	return service, data, shopOpened, calls, printed, warned, screenOpened
end

local player = {}
local shopType = { Name = "Shop" }

-- Live server: onboarding steps are sent once, the shop funnel needs an opening first.
local service, data, _, calls, printed = load(false)
data.PlayerLoaded:Fire(player)
service:Onboarding(player, "FirstCoin")
service:Onboarding(player, "FirstCoin")
assert(#calls == 2 and calls[1][3] == 1 and calls[1][4] == "Joined" and calls[2][4] == "FirstCoin")
-- feature: shop
-- What ShopService does on the ShopOpened packet (the shop feature owns it, so analytics never names it).
local function openShop(target: any, who: any)
	target:Onboarding(who, "OpenedShop")
	target:ShopStep(who, "Opened")
end
service:ShopStep(player, "Purchased", "RedHat")
assert(#calls == 2, "Purchased before Opened is ignored")
openShop(service, player)
service:ShopStep(player, "Purchased", "RedHat")
assert(
	calls[4][1] == "LogFunnelStepEvent"
		and calls[4][3] == "Shop"
		and calls[4][4] == "guid1"
		and calls[4][5] == 1
)
assert(calls[5][4] == "guid1" and calls[5][5] == 2 and calls[5][7].Item == "RedHat")
openShop(service, player)
assert(calls[6][4] == "guid2", "each opening starts a new funnel session")
-- end feature: shop
service:Economy(player, "Sink", 3, shopType, "RedHat")
local economy = calls[#calls]
assert(
	economy[1] == "LogEconomyEvent"
		and economy[3] == "Sink"
		and economy[5] == 3
		and economy[6] == 7
		and economy[7] == "Shop"
)
assert(#printed == 0)
assert(not pcall(service.Onboarding, service, player, "Typo"), "unknown steps fail loudly")
data.PlayerReleasing:Fire(player)
service:Onboarding(player, "FirstPurchase")
assert(calls[#calls] == economy, "nothing is sent after the player leaves")

-- Studio prints instead of calling Roblox.
local studioService, studioData, _, studioCalls, studioPrinted = load(true)
studioData.PlayerLoaded:Fire(player)
studioService:Custom(player, "DailyStreak", 2)
assert(
	#studioCalls == 0
		and studioPrinted[1] == "[Analytics] onboarding 1 Joined"
		and studioPrinted[2] == "[Analytics] custom DailyStreak 2"
)

-- Analytics failures never throw into gameplay.
local failingService, failingData, _, _, _, warned = load(false, true)
failingData.PlayerLoaded:Fire(player)
failingService:Custom(player, "X")
assert(#warned == 2)

-- Session: start on join, screens and stages tracked, end with duration and departure point.
do
	local sessionService, sessionData, _, sessionCalls, _, _, sessionScreen = load(false)
	local leaver = {}
	clock.Now = 5000
	playersService.PlayerAdded:Fire(leaver)
	local start = sessionCalls[#sessionCalls]
	assert(
		start[1] == "LogCustomEvent" and start[3] == "SessionStart" and start[4] == 1,
		"session start sent on join"
	)
	sessionData.PlayerLoaded:Fire(leaver)
	sessionService:Onboarding(leaver, "FirstCoin")
	sessionService:Onboarding(leaver, "OpenedShop")
	local before = #sessionCalls
	-- The client's ScreenOpened packet (UIController, every screen it opens) is forwarded to telemetry.
	sessionScreen.OnServerEvent:Fire(leaver, "Hud")
	local screen = sessionCalls[#sessionCalls]
	assert(
		#sessionCalls == before + 1
			and screen[1] == "LogCustomEvent"
			and screen[3] == "ScreenOpened"
			and screen[5].CustomField01 == "Hud",
		"a ScreenOpened packet from the client reports the screen"
	)
	before = #sessionCalls
	sessionScreen.OnServerEvent:Fire(leaver, "NotAScreen")
	sessionService:ScreenOpened(leaver, "NotAScreen")
	assert(#sessionCalls == before, "unknown screen names from clients are ignored")
	local departureStage = "None"
	-- feature: platformer
	sessionService:StageReached(leaver, 3, "Lava")
	local stage = sessionCalls[#sessionCalls]
	assert(
		stage[1] == "LogProgressionEvent"
			and stage[3] == "Stage"
			and stage[4] == "Start"
			and stage[5] == 3
			and stage[6] == "Lava",
		"stage reached is a progression start"
	)
	departureStage = "3 Lava"
	-- end feature: platformer
	clock.Now = 5000 + 754
	playersService.PlayerRemoving:Fire(leaver)
	local ending = sessionCalls[#sessionCalls]
	assert(
		ending[1] == "LogCustomEvent" and ending[3] == "SessionEnd" and ending[4] == 754,
		"session end carries the duration in seconds"
	)
	assert(
		ending[5].CustomField01 == "Hud"
			and ending[5].CustomField02 == departureStage
			and ending[5].CustomField03 == "OpenedShop",
		"session end carries the departure point: last screen, stage and onboarding step"
	)
	before = #sessionCalls
	playersService.PlayerRemoving:Fire(leaver)
	assert(#sessionCalls == before, "a session ends once")

	-- A player who leaves during loading departs from "Loading" with no stage or step.
	local early = {}
	playersService.PlayerAdded:Fire(early)
	clock.Now += 4
	playersService.PlayerRemoving:Fire(early)
	ending = sessionCalls[#sessionCalls]
	assert(
		ending[3] == "SessionEnd"
			and ending[4] == 4
			and ending[5].CustomField01 == "Loading"
			and ending[5].CustomField02 == "None"
			and ending[5].CustomField03 == "None"
	)
end

-- Shutdown: every open session ends, and DataService's release after our Destroy still reaches us.
do
	local shutdownService, shutdownData, _, shutdownCalls = load(false)
	local stayer = {}
	clock.Now = 9000
	playersService.PlayerAdded:Fire(stayer)
	shutdownData.PlayerLoaded:Fire(stayer)
	clock.Now = 9030
	H.shutdown(shutdownData, { shutdownService }, { stayer })
	local ending = shutdownCalls[#shutdownCalls]
	assert(ending[3] == "SessionEnd" and ending[4] == 30, "shutdown ends the open session")
	local before = #shutdownCalls
	shutdownService:Onboarding(stayer, "FirstPurchase")
	assert(#shutdownCalls == before, "the shutdown release cleared the player's funnel state")
end

-- Studio prints the session events so scenarios can read them from the console.
do
	local _, _, _, _, sessionPrinted = load(true)
	local visitor = {}
	clock.Now = 100
	playersService.PlayerAdded:Fire(visitor)
	clock.Now = 160
	playersService.PlayerRemoving:Fire(visitor)
	assert(sessionPrinted[1] == "[Analytics] session start", sessionPrinted[1])
	assert(sessionPrinted[2] == "[Analytics] session end 60 Loading None None", sessionPrinted[2])
end

-- Every screen UIController can open is on the allowlist, so none of them is silently dropped.
do
	local allowlist =
		string.match(fs.readFile("src/server/Services/TelemetryService.luau"), "local SCREENS =%s*(%b{})")
	assert(allowlist, "SCREENS allowlist not found")
	local registry = string.match(
		fs.readFile("src/client/Controllers/UIController/init.luau"),
		"local modules[^=]*=%s*(%b{})"
	)
	assert(registry, "UIController screen registry not found")
	local count = 0
	for name in string.gmatch(registry, "(%w+)%s*=%s*require") do
		count += 1
		assert(
			string.find(allowlist, `"{name}"`, 1, true),
			`UIController screen {name} missing from TelemetryService SCREENS`
		)
	end
	assert(count > 0, "no UIController screens found")
end

-- Every analytics call goes through TelemetryService: no other source file names AnalyticsService.
local MODULE = "src/server/Services/TelemetryService.luau"
local offenders = {}
local function scan(directory: string)
	for _, name in fs.readDir(directory) do
		local path = `{directory}/{name}`
		if fs.isDir(path) then
			scan(path)
		elseif path ~= MODULE and string.find(fs.readFile(path), "AnalyticsService", 1, true) then
			table.insert(offenders, path)
		end
	end
end
scan("src")
assert(#offenders == 0, `AnalyticsService used outside {MODULE}: {table.concat(offenders, ", ")}`)

print(
	"PASS telemetry: onboarding once, shop funnel sessions, economy, session start/end with departure point, shutdown release, screens (packet forwarded, allowlist matches UIController), stages, Studio printing, failures contained, single analytics module"
)
return true
