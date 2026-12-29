--!strict

-- The core services, then every feature's (src/server/Features/<Name>/*Service, found by FeatureLoader). Lifecycle
-- orders them by their Dependencies.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FeatureLoader = require(ReplicatedStorage.FeatureLoader)
local Lifecycle = require(ReplicatedStorage.Lifecycle)
local PlayerData = require(script.Parent.Data.PlayerData)

for _, fields in FeatureLoader.Load(script.Parent, "^Data$") do
	PlayerData.Register(fields)
end

local services: { Lifecycle.System } = {
	require(script.Parent.Services.DataService),
	require(script.Parent.Services.TelemetryService),
	require(script.Parent.Services.NotificationService),
	require(script.Parent.Services.DebugService),
	require(script.Parent.Services.GameService),
	require(script.Parent.Services.ComponentService),
}
for _, service in FeatureLoader.Load(script.Parent, "Service$") do
	table.insert(services, service)
end

return services
