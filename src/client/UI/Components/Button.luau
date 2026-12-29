--!strict

-- Button: the only tappable control but the Card. Sizes S (a square sign), M and L (a word, an icon, a price), Tab (a
-- menu's rail: icon then word, as wide as its place), Key (a HUD key: the icon over its word) and Close. Colours come
-- from its Theme.Variant; disabled keeps the shape and greys the face; a red dot marks news. The hit box is never
-- under Theme.Size.Tap.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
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
	elseif size == "Tab" then
		return Vector2.new(Theme.Menu.Rail, s.Tap)
	end
	return Vector2.new(s.Button[size], s.Tap)
end

local function plateOf(props: Types.ButtonProps): Types.Plate
	if props.Enabled == false then
		return Theme.Plates.Disabled
	elseif props.Size == "Tab" then
		return if props.Variant == "Selected" then Theme.Plates.TabOn else Theme.Plates.Tab
	end
	local fallback = if props.Size == "Close"
		then "Danger"
		elseif props.Size == "Key" then "Plain"
		else "Primary"
	return (Theme.Plates :: any)[(Theme.Variant :: any)[props.Variant or fallback]]
end

function Button.new(props: Types.ButtonProps): Types.Button
	local trove = Trove.new()
	local current: Types.ButtonProps = table.clone(props)
	local size: Types.ButtonSize = current.Size or "M"
	local extent = Button.Extent(size)
	local s, space = Theme.Size, Theme.Space

	local root = trove:Add(Primitives.Hit("Button")) :: ImageButton
	root.Name = current.Name or "Button"
	root.Size = UDim2.fromOffset(extent.X, extent.Y)

	-- The drawn key, scaled by a press (the hit box never moves).
	local body = Primitives.Frame("Button")
	body.Name = "Body"
	body.AnchorPoint = Vector2.new(0.5, 0.5)
	body.Position = UDim2.fromScale(0.5, 0.5)
	body.Size = UDim2.fromScale(1, 1)
	body.Parent = root
	local press = Primitives.Scale(body, "PressScale")
	local plate = Primitives.Plate("Button", plateOf(current))
	plate.Surface.Parent = body
	-- A tab comes out of the screen's left edge, the close key fills its top right corner.
	local out = Theme.Scale.Design.X
	local reach = Theme.Menu.Band - s.Tap
	if size == "Tab" then
		plate.Surface.Position = UDim2.fromOffset(-out, 0)
	elseif size == "Close" then
		plate.Surface.Position = UDim2.fromOffset(-space.M, -reach)
		plate.Surface.Size = UDim2.new(1, out, 1, reach)
	end

	local iconSize = if size == "Key" then s.KeyIcon elseif size == "Close" then s.CloseIcon else s.ButtonIcon
	local icon = Primitives.Icon("Star", iconSize, "Button")
	local role: Types.TextRole = if size == "S"
		then "Title"
		elseif size == "L" then "Head"
		elseif size == "Key" or size == "Tab" then "Key"
		else "Body"
	local label = Primitives.Label(role, plateOf(current), "Button")
	label.Name = "Label"
	label.TextXAlignment = Enum.TextXAlignment.Center
	local price = Primitives.Label(role, plateOf(current), "Button")
	price.Name = "Price"
	if size == "Key" then
		-- Icon in the upper part, the word on a strip at the foot.
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, -space.S)
		icon.Parent = plate.Face
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.fromScale(0.5, 1)
		label.Size = UDim2.new(1, space.M + space.M, 0, s.KeyLabel)
		label.Parent = plate.Face
	elseif size == "Close" or size == "S" then
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = if size == "Close" then UDim2.new(0.5, 0, 0.5, -reach) else UDim2.fromScale(0.5, 0.5)
		icon.ZIndex = Theme.ZIndex.Content
		icon.Parent = if size == "Close" then body else plate.Face
		label.Size = UDim2.fromScale(1, 1)
		label.Parent = plate.Face
	elseif size == "Tab" then
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, out, 0.5, 0)
		icon.Parent = plate.Face
		local left = out + s.ButtonIcon + space.S
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Position = UDim2.fromOffset(left, 0)
		label.Size = UDim2.new(1, -left - space.S, 1, 0)
		label.Parent = plate.Face
	else
		local list = Primitives.List(plate.Face, false, space.XS)
		list.HorizontalAlignment = Enum.HorizontalAlignment.Center
		list.VerticalAlignment = Enum.VerticalAlignment.Center
		label.LayoutOrder = 1
		icon.LayoutOrder = 2
		price.LayoutOrder = 3
		icon.Parent = plate.Face
		for _, text in { label, price } do
			text.AutomaticSize = Enum.AutomaticSize.X
			text.Size = UDim2.fromScale(0, 1)
			text.Parent = plate.Face
		end
	end

	local dot = Primitives.Art(Theme.Art.Dot, "Button")
	dot.Name = "Badge"
	dot.AnchorPoint = Vector2.new(1, 0)
	-- Over the corner; a tab's face stops before the end of its place.
	dot.Position = UDim2.new(1, if size == "Tab" then -space.S else space.XS, 0, -space.XS)
	dot.Size = UDim2.fromOffset(s.Dot, s.Dot)
	dot.ZIndex = Theme.ZIndex.Overlay
	dot.Parent = body

	local held = false
	local function render()
		local colours = plateOf(current)
		local enabled = current.Enabled ~= false
		Primitives.Paint(plate, colours, held and enabled)
		if size == "Tab" then
			plate.Surface.Size =
				UDim2.new(1, out - (if current.Variant == "Selected" then 0 else Theme.Menu.TabTip), 1, 0)
		end
		label.TextColor3, price.TextColor3 = colours.Text, colours.Text
		local iconName = if size == "Close" then "Close" else current.Icon
		icon.Visible = iconName ~= nil
		if iconName then
			icon.Image = Primitives.IconId(iconName)
		end
		icon.ImageTransparency = if enabled then 0 else Theme.Look.Dim
		Primitives.Say(label, current.Text or "")
		if size == "Tab" then
			-- A long word in smaller letters.
			local room = extent.X - Theme.Menu.TabTip - s.ButtonIcon - space.S - space.M
			local long = Primitives.Wide(current.Text or "", Theme.Text.Key) > room
			Primitives.Size(label, if long then Theme.Text.Small else Theme.Text.Key)
		end
		label.Visible = current.Text ~= nil
		Primitives.Say(price, current.Price or "")
		price.Visible = current.Price ~= nil
		dot.Visible = current.Badge == true
		root.LayoutOrder = current.LayoutOrder or 0
		root.Active = enabled
	end

	Motion.Press(trove, root, press, function(down: boolean)
		held = down
		render()
	end)
	Primitives.On(trove, root, "Activated", function()
		if current.Enabled ~= false and current.OnClick then
			current.OnClick("")
		end
	end)
	render()

	local handle = {} :: Types.Button
	handle.Instance = root
	function handle.Update(_self: Types.Button, next: Types.ButtonProps)
		current = table.clone(next)
		current.Size = size
		root.Name = next.Name or root.Name
		render()
	end
	function handle.Destroy(_self: Types.Button)
		trove:Destroy()
	end
	return handle
end

return Button
