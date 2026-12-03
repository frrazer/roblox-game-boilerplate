--!strict

-- Studio-only chat commands for testing. Does nothing in a live server: RunService:IsStudio()
-- is false there, so no command exists and no player can trigger these. Each removable feature's commands sit
-- in its own marked block (tools/features/features.json), so `pnpm run feature:remove` takes them with it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Commands = require(script.Parent.Parent.Utils.ChatCommands)
-- feature: inventory
local ShopCatalog = require(ReplicatedStorage.Config.ShopCatalog)
-- end feature: inventory
-- feature: daily
local DailyReward = require(ReplicatedStorage.Utils.DailyReward)
-- end feature: daily

local DebugService = {
	Name = "DebugService",
	Dependencies = { "DataService", "NotificationService" },
	-- Called only from the commands of their own feature blocks below.
	Optional = { "GamePassService", "PetService" },
}
local services: { [string]: any } = {}
local trove = Trove.new()

type Handler = (player: Player, args: { string }) -> string

-- What /reset puts back to zero, one block per feature: each returns the words it adds to the reply.
local resets: { (player: Player, dataService: any) -> string } = {
	function(player, dataService)
		dataService:Set(player, { "Cash" }, 0)
		-- Also clears Pet_Starter, so the starter pet comes back on the next join.
		dataService:Set(player, { "Redeemed" }, {})
		return "cash, codes"
	end,
	-- feature: inventory
	function(player, dataService)
		dataService:Set(player, { "Inventory" }, {})
		dataService:Set(player, { "Equipped" }, "")
		return "inventory, equipped item"
	end,
	-- end feature: inventory
	-- feature: daily
	function(player, dataService)
		dataService:Set(player, { "Daily" }, { LastClaimDay = 0, Streak = 0 })
		return "daily streak"
	end,
	-- end feature: daily
	-- feature: tutorial
	function(player, dataService)
		dataService:Set(player, { "Tutorial" }, {})
		return "tutorial"
	end,
	-- end feature: tutorial
	-- feature: pets
	function(player)
		services.PetService:Reset(player)
		return "pets"
	end,
	-- end feature: pets
}

local handlers: { [string]: Handler } = {
	cash = function(player, args)
		local amount = Commands.Amount(args[1])
		if not amount then
			return "Usage: /cash <whole number>"
		end
		return if services.DataService:AdjustCash(player, amount)
			then `Cash adjusted by {amount}`
			else "Cash change refused"
	end,
	reset = function(player)
		local words = {}
		for _, reset in resets do
			table.insert(words, reset(player, services.DataService))
		end
		return `Reset: {table.concat(words, ", ")}`
	end,
	notify = function(_player, args)
		return table.concat(args, " ")
	end,
	-- feature: inventory
	unlock = function(player)
		for _, item in ShopCatalog.Items do
			services.DataService:Set(player, { "Inventory", item.Id }, true)
		end
		return "All shop items unlocked"
	end,
	-- end feature: inventory
	-- feature: daily
	daily = function(player)
		local data = services.DataService:GetData(player)
		if not data then
			return "Data not loaded"
		end
		-- Pretend the last claim was yesterday so the streak continues.
		services.DataService:Set(player, { "Daily", "LastClaimDay" }, DailyReward.Today(os.time()) - 1)
		return "Daily reward claimable again"
	end,
	-- end feature: daily
	-- feature: robux
	pass = function(player, args)
		local name = args[1]
		if not name then
			return "Usage: /pass <Name from Monetization.GamePasses>"
		end
		local owned = not services.GamePassService:Owns(player, name)
		services.GamePassService:SetOwnedForTesting(player, name, owned)
		return `Pass {name} {if owned then "granted" else "removed"} (testing only)`
	end,
	-- end feature: robux
	-- feature: pets
	pet = function(player, args)
		local id = args[1]
		if not id then
			return "Usage: /pet <id from Pets/Config>"
		end
		local ok, reason = services.PetService:Grant(player, id)
		return if ok then `Pet {id} collected` else `Pet {id} refused: {reason}`
	end,
	-- end feature: pets
}

function DebugService.Init(_self: any, registry: { [string]: any })
	services = registry
end

function DebugService.Start(_self: any)
	if not RunService:IsStudio() then
		return
	end
	local folder = trove:Add(Instance.new("Folder"))
	folder.Name = "DebugCommands"
	local names = {}
	for name in handlers do
		table.insert(names, `/{name}`)
		local command = Instance.new("TextChatCommand")
		command.Name = name
		command.PrimaryAlias = `/{name}`
		command.Parent = folder
		trove:Connect(command.Triggered, function(source: TextSource, text: string)
			local player = Players:GetPlayerByUserId(source.UserId)
			local commandName, args = Commands.Parse(text)
			local handler = commandName and handlers[commandName]
			if player and handler then
				services.NotificationService:Send(player, handler(player, args))
			end
		end)
	end
	folder.Parent = TextChatService
	table.sort(names)
	print(`[DebugService] Studio commands ready: {table.concat(names, ", ")}`)
end

function DebugService.Destroy(_self: any)
	trove:Clean()
end

return DebugService
