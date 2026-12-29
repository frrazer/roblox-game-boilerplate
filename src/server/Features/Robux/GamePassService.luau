--!strict

-- Caches game pass ownership as player attributes (Pass_<Name>) so servers and clients can read it without
-- yielding. Ownership always comes from Roblox on the server: UserOwnsGamePassAsync on join and the server-side
-- PromptGamePassPurchaseFinished event, re-checked before the pass is granted and reported. Ids live in
-- Features/Robux/Monetization; 0 is a placeholder (not created yet) and is never checked.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Monetization = require(ReplicatedStorage.Features.Robux.Monetization)

local GamePassService = { Name = "GamePassService", Dependencies = { "TelemetryService" } }
local services: { [string]: any } = {}
local connections: { RBXScriptConnection } = {}

local function attribute(name: string): string
	return `Pass_{name}`
end

-- Asks Roblox, retrying with backoff: a throttled check must not cost a paying player their pass.
-- Returns nil when every attempt failed or the player left.
local function ownsOnRoblox(player: Player, name: string, id: number, attempts: number): boolean?
	for attempt = 1, attempts do
		local ok, owns =
			pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, id)
		if ok then
			return owns == true
		end
		if attempt == attempts or player.Parent ~= Players then
			warn(`[GamePassService] Ownership check failed for {name}: {owns}`)
			return nil
		end
		task.wait(math.min(2 ^ attempt, 60))
	end
	return nil
end

local function refresh(player: Player)
	for name, pass in Monetization.GamePasses do
		if pass.Id ~= 0 then
			-- Retried for as long as the player stays: an outage on join must not hide a paid pass all session.
			task.spawn(function()
				if ownsOnRoblox(player, name, pass.Id, math.huge) and player.Parent == Players then
					player:SetAttribute(attribute(name), true)
				end
			end)
		end
	end
end

local function purchaseFinished(player: Player, passId: number, purchased: boolean)
	if not purchased or passId == 0 then
		return
	end
	for name, pass in Monetization.GamePasses do
		if pass.Id == passId and player:GetAttribute(attribute(name)) ~= true then
			-- A failed check trusts the server-side event; only an explicit "not owned" refuses.
			if ownsOnRoblox(player, name, passId, 4) == false then
				warn(`[GamePassService] {name} reported purchased but not owned; not granted`)
				return
			end
			if player:GetAttribute(attribute(name)) == true then
				return -- granted by a concurrent event while the check yielded
			end
			player:SetAttribute(attribute(name), true)
			local ok, info = pcall(
				MarketplaceService.GetProductInfoAsync,
				MarketplaceService,
				passId,
				Enum.InfoType.GamePass
			)
			local price = if ok
					and type(info) == "table"
					and type(info.PriceInRobux) == "number"
				then info.PriceInRobux
				else 0
			services.TelemetryService:Purchase(player, "GamePass", name, price)
		end
	end
end

function GamePassService.Init(_self: any, registry: { [string]: any })
	services = registry
end

function GamePassService.Owns(_self: any, player: Player, name: string): boolean
	return player:GetAttribute(attribute(name)) == true
end

-- Studio testing only (DebugService); real ownership always comes from Roblox.
function GamePassService.SetOwnedForTesting(_self: any, player: Player, name: string, owned: boolean)
	player:SetAttribute(attribute(name), if owned then true else nil)
end

function GamePassService.Start(_self: any)
	table.insert(connections, Players.PlayerAdded:Connect(refresh))
	table.insert(
		connections,
		MarketplaceService.PromptGamePassPurchaseFinished:Connect(
			function(player: Player, passId: number, purchased: boolean)
				task.spawn(purchaseFinished, player, passId, purchased)
			end
		)
	)
	for _, player in Players:GetPlayers() do
		task.spawn(refresh, player)
	end
end

function GamePassService.Destroy(_self: any)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

return GamePassService
