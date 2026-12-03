--!strict
-- Platformer genre module, client side (docs/features/platformer.md). Presentation only: outlines the
-- start pad of the stage this player respawns at, read from the PlatformerStage attribute the server sets.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local UI = require(script.Parent.Parent:WaitForChild("UI"))

local PlatformerController = { Name = "PlatformerController", Dependencies = {} }
local trove = Trove.new()
local highlight: Highlight? = nil

local function pad(stage: number): BasePart?
	local course = workspace:FindFirstChild("Platformer")
	if not course then
		return nil
	end
	for _, child in course:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("PlatformerStage") == stage then
			return child
		end
	end
	return nil
end

local function refresh()
	local current = highlight
	if not current then
		return
	end
	local stage = Players.LocalPlayer:GetAttribute("PlatformerStage")
	local target = if type(stage) == "number" then pad(stage) else nil
	current.Adornee = target
	current.Enabled = target ~= nil
end

function PlatformerController.Init(_self: any, _controllers: { [string]: any }) end

function PlatformerController.Start(_self: any)
	local outline = Instance.new("Highlight")
	outline.Name = "PlatformerCheckpoint"
	outline.FillTransparency = 0.6
	outline.FillColor = UI.Theme.World.Checkpoint
	outline.OutlineColor = UI.Theme.World.CheckpointLine
	outline.DepthMode = Enum.HighlightDepthMode.Occluded
	outline.Enabled = false
	outline.Parent = workspace
	highlight = trove:Add(outline)
	trove:Connect(Players.LocalPlayer:GetAttributeChangedSignal("PlatformerStage"), refresh)
	-- The course is built by the server and may replicate after this client starts.
	trove:Connect(workspace.ChildAdded, function(child: Instance)
		if child.Name == "Platformer" then
			task.defer(refresh)
		end
	end)
	refresh()
end

function PlatformerController.Destroy(_self: any)
	trove:Destroy()
	highlight = nil
end

return PlatformerController
