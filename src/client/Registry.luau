--!strict

-- The core controllers, then every feature's (src/client/Features/<Name>/*Controller, found by FeatureLoader).
-- Lifecycle orders them by their Dependencies.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FeatureLoader = require(ReplicatedStorage.FeatureLoader)
local Lifecycle = require(ReplicatedStorage.Lifecycle)

local controllers: { Lifecycle.System } = {
	require(script.Parent.Controllers.DataController),
	require(script.Parent.Controllers.AppController),
	require(script.Parent.Controllers.SoundController),
	require(script.Parent.Controllers.UIController),
	require(script.Parent.Controllers.ComponentController),
}
for _, controller in FeatureLoader.Load(script.Parent, "Controller$") do
	table.insert(controllers, controller)
end

return controllers
