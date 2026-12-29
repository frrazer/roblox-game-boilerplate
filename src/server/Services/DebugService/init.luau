--!strict

-- Studio-only chat commands for testing. Does nothing in a live server: RunService:IsStudio()
-- is false there, so no command exists and no player can trigger these. A feature adds its own through a Commands
-- module (src/server/Features/<Name>/Commands.luau): Commands (name -> handler) and Reset (its part of /reset).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local Trove = require(ReplicatedStorage.Packages.Trove)
local FeatureLoader = require(ReplicatedStorage.FeatureLoader)
local Commands = require(script.Parent.Parent.Utils.ChatCommands)

local DebugService = {
	Name = "DebugService",
	Dependencies = { "DataService", "NotificationService" },
}
local services: { [string]: any } = {}
local trove = Trove.new()

type Handler = (player: Player, args: { string }, services: { [string]: any }) -> string
type FeatureCommands = {
	Commands: { [string]: Handler }?,
	-- Puts the feature's saved data back to zero; returns the words it adds to the reply.
	Reset: ((player: Player, services: { [string]: any }) -> string)?,
}
local features: { FeatureCommands } = {}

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
		services.DataService:Set(player, { "Cash" }, 0)
		-- Also clears every one-time grant (codes, the starter pet), so they come back.
		services.DataService:Set(player, { "Redeemed" }, {})
		local words = { "cash, codes" }
		for _, feature in features do
			if feature.Reset then
				table.insert(words, feature.Reset(player, services))
			end
		end
		return `Reset: {table.concat(words, ", ")}`
	end,
	notify = function(_player, args)
		return table.concat(args, " ")
	end,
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
	features = FeatureLoader.Load(script.Parent.Parent, "^Commands$")
	for _, feature in features do
		local commands: { [string]: Handler } = if feature.Commands then feature.Commands else {}
		for name, handler in commands do
			handlers[name] = handler
		end
	end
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
				services.NotificationService:Send(player, handler(player, args, services))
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
