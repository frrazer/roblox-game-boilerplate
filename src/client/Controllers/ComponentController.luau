--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FeatureLoader = require(ReplicatedStorage.FeatureLoader)

-- Components open screens (the leaderboard board's View all prompt) through UIController.
local ComponentController = { Name = "ComponentController", Dependencies = { "UIController" } }
local registry: { [string]: any } = {}
local components: { any } = {}

function ComponentController.Init(_self: any, controllers: { [string]: any })
	registry = controllers
end

function ComponentController.Start(_self: any)
	for _, create in FeatureLoader.Components(script.Parent.Parent) do
		table.insert(components, create(registry))
	end
end

function ComponentController.Destroy(_self: any)
	for index = #components, 1, -1 do
		components[index]:Destroy()
	end
	table.clear(components)
end

return ComponentController
