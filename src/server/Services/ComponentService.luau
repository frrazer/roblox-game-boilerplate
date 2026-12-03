--!strict

local ComponentService = {
	Name = "ComponentService",
	Dependencies = { "DataService", "TelemetryService" },
	-- Coin.luau's bonuses and tutorial step, from removable features (tools/features/features.json).
	Optional = { "GamePassService", "CommunityService", "TutorialService" },
}
local factories: { (services: { [string]: any }) -> any } = {
	require(script.Parent.Parent.Components.Coin),
	require(script.Parent.Parent.Components.Rig),
	require(script.Parent.Parent.Components.Openable),
}
local registry: { [string]: any } = {}
local components: { any } = {}

function ComponentService.Init(_self: any, services: { [string]: any })
	registry = services
end

function ComponentService.Start(_self: any)
	for _, create in factories do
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
