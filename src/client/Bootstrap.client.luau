--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local function waitForModules(source: Instance, copy: Instance)
	for _, child in source:GetChildren() do
		if child:IsA("ModuleScript") or child:IsA("Folder") then
			waitForModules(child, copy:WaitForChild(child.Name))
		end
	end
end

if not game:IsLoaded() then
	game.Loaded:Wait()
end
waitForModules(StarterPlayer:WaitForChild("StarterPlayerScripts"), script.Parent)

local Lifecycle = require(ReplicatedStorage.Lifecycle)
local controllers = require(script.Parent.Registry)
local runtime = Lifecycle.new(controllers)

script.Destroying:Connect(function()
	runtime:Destroy()
end)

runtime:Start()
script:SetAttribute("Ready", true)
