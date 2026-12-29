--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FeatureLoader = require(ReplicatedStorage.FeatureLoader)

local ComponentService = {
	Name = "ComponentService",
	Dependencies = { "DataService", "TelemetryService" },
	-- Coin.luau's bonuses and tutorial step, from features a game may not have.
	Optional = { "GamePassService", "CommunityService", "TutorialService" },
}
local registry: { [string]: any } = {}
local components: { any } = {}

function ComponentService.Init(_self: any, services: { [string]: any })
	registry = services
end

function ComponentService.Start(_self: any)
	for _, create in FeatureLoader.Components(script.Parent.Parent) do
		table.insert(components, create(registry))
	end
end

function ComponentService.Destroy(_self: any)
	for index = #components, 1, -1 do
		components[index]:Destroy()
	end
	table.clear(components)
end

return ComponentService
