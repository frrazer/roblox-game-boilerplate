--!strict

-- Display: a value pill (coins, a timer): a cream Display zone with its icon overhanging the left end and the
-- value in Body text. The value label carries the display's Name (tests and tutorials find it); the pill is
-- "<Name>Display". Bump pops it when the value rises.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Motion = require(script.Parent.Parent.Motion)
local Primitives = require(script.Parent.Parent.Primitives)
local Theme = require(script.Parent.Parent.Theme)
local Types = require(script.Parent.Parent.Types)

local Display = {}

function Display.new(props: Types.DisplayProps): Types.Display
	local trove = Trove.new()
	local s = Theme.Size
	local root = trove:Add(Primitives.Frame("Display")) :: Frame
	root.Name = `{props.Name}Display`
	root.Size = UDim2.fromOffset(s.DisplayWidth, s.Display)
	-- Everything sits in a centred body, so a bump grows from the middle wherever the pill is anchored.
	local body = Primitives.Frame("Display")
	body.Name = "Body"
	body.AnchorPoint = Vector2.new(0.5, 0.5)
	body.Position = UDim2.fromScale(0.5, 0.5)
	body.Size = UDim2.fromScale(1, 1)
	body.Parent = root
	local bump = Primitives.Scale(body, "BumpScale")
	local plate = Primitives.Plate("Display", "Pill", nil, nil, Theme.Look.Depth)
	plate.Surface.Size = UDim2.fromScale(1, 1)
	plate.Surface.ZIndex = Theme.ZIndex.Base
	Primitives.Paint(plate, Theme.Plates.Display, false, false)
	plate.Surface.Parent = body
	local icon = Primitives.Icon(props.Icon, s.DisplayIcon, "Display")
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, -s.DisplayOut, 0.5, 0)
	icon.ZIndex = Theme.ZIndex.Content
	icon.Parent = body
	local value = Primitives.Label("Body", Theme.Plates.Display, "Display")
	value.Name = props.Name
	-- Centred on the face above the lip, right of the icon.
	value.Position = UDim2.fromOffset(s.DisplayIcon - s.DisplayOut, 0)
	value.Size = UDim2.new(1, s.DisplayOut - s.DisplayIcon - Theme.Space.M, 1, -Theme.Look.Depth)
	value.TextXAlignment = Enum.TextXAlignment.Center
	value.ZIndex = Theme.ZIndex.Content
	value.Text = props.Text
	value.Parent = body

	local handle = {} :: Types.Display
	handle.Instance = root
	function handle.SetText(_self: Types.Display, text: string)
		value.Text = text
	end
	function handle.Bump(_self: Types.Display)
		Motion.Pop(bump, Theme.Motion.Bump)
	end
	function handle.Destroy(_self: Types.Display)
		trove:Destroy()
	end
	return handle
end

return Display
