--!strict

-- Button: the only tappable control, drawn as THE keycap. Variants are Theme.Variant colours; sizes M and L
-- (an icon and a word on a pill), Key (a HUD key: the icon over its word) and Close (a round red key whose
-- face is Theme.Menu.Close inside a full Theme.Size.Tap hit box). Disabled keeps the shape and greys the face;
-- a corner Badge marks news (SALE, a count). The hit box is never under Theme.Size.Tap.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Badge = require(script.Parent.Badge)
local Motion = require(script.Parent.Parent.Motion)
local Primitives = require(script.Parent.Parent.Primitives)
local Theme = require(script.Parent.Parent.Theme)
local Types = require(script.Parent.Parent.Types)

local Button = {}

-- The hit box of a size, in design px.
function Button.Extent(size: Types.ButtonSize): Vector2
	local s = Theme.Size
	if size == "Key" then
		return s.Key
	elseif size == "Close" then
		return Vector2.new(s.Tap, s.Tap)
	end
	local height = math.max(s.Button[size], s.Tap)
	return Vector2.new(s.ButtonWidth[size], height)
end

local function plateOf(props: Types.ButtonProps): Types.Plate
	if props.Enabled == false then
		return Theme.Plates.Disabled
	end
	local fallback = if props.Size == "Key"
		then "Blue"
		elseif props.Size == "Close" then "Danger"
		else "Primary"
	local name = (Theme.Variant :: any)[props.Variant or fallback]
	return (Theme.Plates :: any)[name]
end

function Button.new(props: Types.ButtonProps): Types.Button
	local trove = Trove.new()
	local current: Types.ButtonProps = table.clone(props)
	local size: Types.ButtonSize = current.Size or "M"
	local extent = Button.Extent(size)
	local s = Theme.Size

	local root = trove:Add(Primitives.Hit("Button")) :: ImageButton
	root.Name = current.Name or "Button"
	root.Size = UDim2.fromOffset(extent.X, extent.Y)

	-- The drawn key, scaled by a press (the hit box never moves).
	local body = Primitives.Frame("Button")
	body.Name = "Body"
	body.AnchorPoint = Vector2.new(0.5, 0.5)
	body.Position = UDim2.fromScale(0.5, 0.5)
	body.Size = if size == "Close"
		then UDim2.fromOffset(Theme.Menu.Close, Theme.Menu.Close)
		elseif size == "Key" then UDim2.fromScale(1, 1)
		else UDim2.new(1, 0, 0, s.Button[size])
	body.Parent = root
	local press = Primitives.Scale(body, "PressScale")
	local plate =
		Primitives.Plate("Button", if size == "Key" then nil elseif size == "Close" then "Round" else "Pill")
	plate.Surface.Size = UDim2.fromScale(1, 1)
	plate.Surface.ZIndex = Theme.ZIndex.Base
	plate.Surface.Parent = body

	local iconSize = if size == "Key"
		then s.KeyIcon
		elseif size == "Close" then Theme.Menu.Close // 2
		else s.ButtonIcon[size]
	local icon = Primitives.Icon("Star", iconSize, "Button")
	icon.ZIndex = Theme.ZIndex.Content
	local label = Primitives.Label(if size == "Key" then "Key" else "Body", plateOf(current), "Button")
	label.Name = "Label"
	label.ZIndex = Theme.ZIndex.Content
	label.TextXAlignment = Enum.TextXAlignment.Center
	if size == "Key" then
		-- Icon in the upper part, the word on a strip at the foot.
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, Theme.Space.S)
		icon.Parent = body
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.new(0.5, 0, 1, -Theme.Space.XS)
		label.Size = UDim2.new(1, -Theme.Space.XS, 0, s.KeyLabel)
		label.Parent = body
	elseif size == "Close" then
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Parent = body
	else
		local row = Primitives.Frame("Button")
		row.Name = "Content"
		row.Size = UDim2.fromScale(1, 1)
		row.ZIndex = Theme.ZIndex.Content
		row.Parent = body
		local list = Primitives.List(row, false, Theme.Space.XS)
		list.HorizontalAlignment = Enum.HorizontalAlignment.Center
		list.VerticalAlignment = Enum.VerticalAlignment.Center
		icon.LayoutOrder = 1
		icon.Parent = row
		label.LayoutOrder = 2
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.fromScale(0, 1)
		label.Parent = row
	end
	local _, setBadge = Badge.Corner(body)

	local held = false
	local function paint()
		local colours = plateOf(current)
		Primitives.Paint(plate, colours, held and current.Enabled ~= false, true)
		Primitives.Tint(label, colours)
		icon.ImageTransparency = if current.Enabled == false then Theme.Look.DisabledIcon else 0
	end
	local function render()
		local iconName = if size == "Close" then "Close" else current.Icon
		icon.Visible = iconName ~= nil
		if iconName then
			Primitives.SetIcon(icon, iconName)
		end
		label.Text = current.Text or ""
		label.Visible = current.Text ~= nil and size ~= "Close"
		root.LayoutOrder = current.LayoutOrder or 0
		root.Active = current.Enabled ~= false
		setBadge(current.Badge)
		paint()
	end

	Motion.Press(trove, root, press, function(down: boolean)
		held = down and current.Enabled ~= false
		paint()
	end)
	Primitives.On(trove, root, "Activated", function()
		if current.Enabled ~= false and current.OnClick then
			current.OnClick()
		end
	end)
	render()

	local handle = {} :: Types.Button
	handle.Instance = root
	function handle.Update(_self: Types.Button, patch: Types.ButtonProps)
		for key, value in patch :: any do
			(current :: any)[key] = value
		end
		-- Badge = nil cannot be sent in a patch: an empty Badge string clears it.
		if current.Badge == "" then
			current.Badge = nil
		end
		render()
	end
	function handle.Destroy(_self: Types.Button)
		trove:Destroy()
	end
	return handle
end

return Button
