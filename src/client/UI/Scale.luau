--!strict

-- The one kit scale (Types.Fit): watches a kit screen's safe area, the camera viewport and touch input, sets
-- the root's KitScale and hands every change to the screen's layout callback.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Layout = require(script.Parent.Layout)
local Primitives = require(script.Parent.Primitives)
local Theme = require(script.Parent.Theme)
local Types = require(script.Parent.Types)

local Scale = {}

-- The whole screen, notch included (Camera.ViewportSize leaves the notch out).
local function screenPx(): Vector2
	local screen = GuiService:GetInsetArea(Enum.ScreenInsets.None)
	return Vector2.new(screen.Width, screen.Height)
end

-- The current fit of a mounted screen (its ScreenGui's safe-area size).
function Scale.Measure(gui: ScreenGui): Types.Fit
	local area = gui.AbsoluteSize
	if area.X <= 0 or area.Y <= 0 then
		area = Theme.Scale.Design
	end
	local bar = GuiService.TopbarInset
	local core = bar.Min.X - gui.AbsolutePosition.X
	local above = if gui.DisplayOrder == Theme.Layer.Hud then bar.Height else 0
	return Layout.Fit(area, screenPx(), UserInputService.TouchEnabled, math.max(0, core), above)
end

-- Applies the fit now and on every resize; `onFit` lays the screen out in design px. A UIScale also scales the
-- frame it sits in, so the full-screen root is sized 1/S: it then spans exactly the safe area, Fit.Area wide.
function Scale.Watch(trove: any, gui: ScreenGui, frame: Frame, scale: UIScale, onFit: (Types.Fit) -> ())
	local function apply()
		local fit = Scale.Measure(gui)
		scale.Scale = fit.S
		frame.Size = UDim2.fromScale(1 / fit.S, 1 / fit.S)
		onFit(fit)
	end
	Primitives.OnChange(trove, gui, "AbsoluteSize", apply)
	Primitives.OnChange(trove, UserInputService, "TouchEnabled", apply)
	Primitives.OnChange(trove, GuiService, "TopbarInset", apply)
	local camera = Workspace.CurrentCamera
	if camera then
		Primitives.OnChange(trove, camera, "ViewportSize", apply)
	end
	apply()
end

-- Creates a kit screen in PlayerGui on a Theme.Layer (Primitives.Screen: inside the safe area, a modal one up to the
-- screen's top edge) and keeps its root
-- scaled. Components go in root.Frame; root:OnFit lays them out now and after every resize.
function Scale.Mount(name: string, layer: number): Types.Root
	local trove = Trove.new()
	local gui, frame, scale = Primitives.Screen(name, layer)
	trove:Add(gui)
	-- Parented first: Fit measures the screen it is on.
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local callbacks: { (Types.Fit) -> () } = {}
	local root = {} :: Types.Root
	root.Gui = gui
	root.Frame = frame
	function root.OnFit(_self: Types.Root, callback: (Types.Fit) -> ())
		table.insert(callbacks, callback)
		callback(root.Fit)
	end
	function root.Destroy(_self: Types.Root)
		table.clear(callbacks)
		trove:Destroy()
	end
	Scale.Watch(trove, gui, frame, scale, function(fit: Types.Fit)
		root.Fit = fit
		for _, callback in callbacks do
			callback(fit)
		end
	end)
	return root
end

return Scale
