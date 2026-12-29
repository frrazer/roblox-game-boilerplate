--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- This script can run before the rest of StarterPlayerScripts is copied next to it. Features are found by listing
-- folders (FeatureLoader), so a half-copied folder would silently lose some: wait for the whole of each.
if not game:IsLoaded() then
	game.Loaded:Wait()
end
for _, source in game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts"):GetChildren() do
	local copy = script.Parent:WaitForChild(source.Name)
	while #copy:GetDescendants() < #source:GetDescendants() do
		task.wait()
	end
end

local Lifecycle = require(ReplicatedStorage:WaitForChild("Lifecycle"))
local controllers = require(script.Parent.Registry)
local runtime = Lifecycle.new(controllers)

script.Destroying:Connect(function()
	runtime:Destroy()
end)

runtime:Start()
script:SetAttribute("Ready", true)
