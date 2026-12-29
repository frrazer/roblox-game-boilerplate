--!strict

-- Display: a value pill (coins, a timer): its icon hangs over the left end, the value in Body text. The value label
-- carries the display's Name (tests and tutorials find it); the pill is "<Name>Display". Bump pops it when the value rises.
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
	local plate = Primitives.Plate("Display", Theme.Plates.Pill)
	local over = s.DisplayIcon / 3
	plate.Surface.Position = UDim2.fromOffset(over, 0)
	plate.Surface.Size = UDim2.new(1, -over, 1, 0)
	plate.Surface.Parent = body
	local icon = Primitives.Lifted("Display")
	icon.Set(props.Icon)
	icon.Frame.Size = UDim2.fromOffset(s.DisplayIcon, s.DisplayIcon)
	icon.Frame.AnchorPoint = Vector2.new(0, 0.5)
	icon.Frame.Position = UDim2.fromScale(0, 0.5)
	icon.Frame.ZIndex = Theme.ZIndex.Content
	icon.Frame.Parent = body
	local value = Primitives.Label("Body", Theme.Plates.Pill, "Display")
	value.Name = props.Name
	local left = s.DisplayIcon - over
	value.Position = UDim2.fromOffset(left, 0)
	value.Size = UDim2.new(1, -left - Theme.Space.XS, 1, 0)
	value.TextXAlignment = Enum.TextXAlignment.Center
	Primitives.Say(value, props.Text)
	value.Parent = plate.Face

	local handle = {} :: Types.Display
	handle.Instance = root
	function handle.SetText(_self: Types.Display, text: string)
		Primitives.Say(value, text)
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
