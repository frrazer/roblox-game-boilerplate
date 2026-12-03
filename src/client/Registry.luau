--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lifecycle = require(ReplicatedStorage.Lifecycle)

local controllers: { Lifecycle.System } = {
	require(script.Parent.Controllers.DataController),
	require(script.Parent.Controllers.AppController),
	require(script.Parent.Controllers.SoundController),
	require(script.Parent.Controllers.SettingsController),
	require(script.Parent.Controllers.UIController),
	require(script.Parent.Controllers.PetController),
	require(script.Parent.Controllers.ComponentController),
}

-- Optional genre module (docs/features/platformer.md): registered only when its folder exists, so
-- deleting the module needs no edit here.
local platformer = script.Parent.Controllers:FindFirstChild("PlatformerController")
if platformer and platformer:IsA("ModuleScript") then
	table.insert(controllers, (require :: any)(platformer))
end

return controllers
