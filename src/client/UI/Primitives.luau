--!strict

-- The only module that creates GUI instances (docs/design-system.md). Every object gets an explicit
-- BackgroundTransparency, BorderSizePixel = 0 and a Kit attribute naming its component, so tests can audit any
-- tree. Values come from Theme; components size and place what these return.
local Theme = require(script.Parent.Theme)
local Types = require(script.Parent.Types)

local Primitives = {}

-- Every event connection goes through here (tests replace it to record and fire callbacks).
function Primitives.On(trove: any, object: Instance, event: string, callback: (...any) -> ())
	trove:Connect((object :: any)[event], callback)
end

-- A property change. Outside the engine (Lune) there is no property signal.
function Primitives.OnChange(trove: any, object: Instance, property: string, callback: () -> ())
	pcall(function()
		trove:Connect(object:GetPropertyChangedSignal(property), callback)
	end)
end

local function gui<T>(class: string, kit: string): T
	local object = Instance.new(class) :: any
	object.BackgroundTransparency = 1
	object.BorderSizePixel = 0
	object:SetAttribute("Kit", kit)
	return object
end

local function modifier<T>(class: string, parent: Instance, kit: string, name: string?): T
	local object = Instance.new(class) :: any
	object:SetAttribute("Kit", kit)
	if name then
		object.Name = name
	end
	object.Parent = parent
	return object
end

-- A kit screen: inside the device safe area (never under the notch or the Roblox top bar) on a Theme.Layer, with
-- one full-size root Frame that carries the kit scale. The caller parents it.
function Primitives.Screen(name: string, layer: number): (ScreenGui, Frame, UIScale)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = layer
	gui:SetAttribute("Kit", "Screen")
	local root: Frame = Primitives.Frame("Root")
	root.Name = "KitRoot"
	root.Size = UDim2.fromScale(1, 1)
	local scale: UIScale = modifier("UIScale", root, "Root", "KitScale")
	root.Parent = gui
	return gui, root, scale
end

function Primitives.Frame(kit: string): Frame
	return gui("Frame", kit)
end

-- A solid colour frame (scrim).
function Primitives.Fill(colour: Color3, transparency: number, kit: string): Frame
	local frame: Frame = gui("Frame", kit)
	frame.BackgroundColor3 = colour
	frame.BackgroundTransparency = transparency
	return frame
end

-- A transparent hit box; components put their look inside it.
function Primitives.Hit(kit: string): ImageButton
	local button: ImageButton = gui("ImageButton", kit)
	button.AutoButtonColor = false
	button.Image = ""
	button.Selectable = true
	return button
end

function Primitives.Corner(parent: GuiObject, radius: number): UICorner
	local corner: UICorner = modifier("UICorner", parent, "Corner")
	corner.CornerRadius = UDim.new(0, radius)
	return corner
end

function Primitives.Round(parent: GuiObject): UICorner
	local corner: UICorner = modifier("UICorner", parent, "Corner")
	corner.CornerRadius = UDim.new(0.5, 0)
	return corner
end

function Primitives.Scale(parent: GuiObject, name: string): UIScale
	return modifier("UIScale", parent, "Scale", name)
end

function Primitives.Pad(
	parent: GuiObject,
	top: number,
	right: number,
	bottom: number,
	left: number
): UIPadding
	local pad: UIPadding = modifier("UIPadding", parent, "Pad")
	pad.PaddingTop = UDim.new(0, top)
	pad.PaddingRight = UDim.new(0, right)
	pad.PaddingBottom = UDim.new(0, bottom)
	pad.PaddingLeft = UDim.new(0, left)
	return pad
end

-- A list layout in LayoutOrder.
function Primitives.List(parent: GuiObject, vertical: boolean, gap: number): UIListLayout
	local list: UIListLayout = modifier("UIListLayout", parent, "List")
	list.FillDirection = if vertical then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, gap)
	return list
end

-- Text in a Theme role, coloured for the plate it sits on (a cocoa stroke on colour keys).
function Primitives.Label(role: Types.TextRole, plate: Types.Plate, kit: string): TextLabel
	local label: TextLabel = gui("TextLabel", kit)
	label.FontFace = if role == "Title" then Theme.Font.Display else Theme.Font.Body
	label.TextSize = Theme.Text[role]
	label.TextScaled = false
	label.TextWrapped = false
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Text = ""
	local stroke: UIStroke = modifier("UIStroke", label, kit, "TextStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Color = Theme.Colour.Ink
	stroke.Thickness = if role == "Title" then Theme.TextStroke.Title else Theme.TextStroke.Body
	Primitives.Tint(label, plate)
	return label
end

-- A one-line text field in the Body role; a tap empties it.
function Primitives.Input(plate: Types.Plate, kit: string): TextBox
	local box: TextBox = gui("TextBox", kit)
	box.FontFace = Theme.Font.Body
	box.TextSize = Theme.Text.Body
	box.TextColor3 = plate.Text
	box.PlaceholderColor3 = Theme.Plates.Disabled.Text
	box.TextTruncate = Enum.TextTruncate.AtEnd
	box.ClearTextOnFocus = true
	box.Text = ""
	return box
end

-- Recolours a label for a plate.
function Primitives.Tint(label: TextLabel, plate: Types.Plate)
	label.TextColor3 = plate.Text
	local stroke = label:FindFirstChild("TextStroke")
	if stroke and stroke:IsA("UIStroke") then
		stroke.Enabled = plate.Stroke
	end
end

function Primitives.IconId(name: string): string
	local id = (Theme.Icon :: any)[name]
	assert(type(id) == "string", `unknown icon {name}`)
	return id
end

-- A Theme.Icon, square, fitted.
function Primitives.Icon(name: string, size: number, kit: string): ImageLabel
	local image: ImageLabel = gui("ImageLabel", kit)
	image.Name = "Icon"
	image.Image = Primitives.IconId(name)
	image.ScaleType = Enum.ScaleType.Fit
	image.Size = UDim2.fromOffset(size, size)
	return image
end

function Primitives.SetIcon(image: ImageLabel, name: string)
	image.Image = Primitives.IconId(name)
end

-- A vertical scrolling body that grows its canvas with its list.
function Primitives.Scroll(kit: string): ScrollingFrame
	local scroll: ScrollingFrame = gui("ScrollingFrame", kit)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarThickness = Theme.Menu.Scrollbar
	scroll.ScrollBarImageColor3 = Theme.Colour.Ink
	scroll.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	return scroll
end

-- THE plate: a cocoa outline, a lip, a top-lit face, and on keycaps a gloss band and a streak. Every layer is
-- sized in scale plus offset, so the plate follows whatever size the caller gives the returned surface.
-- shape: "Pill" (round ends), "Round" (a circle) or nil (Theme.Look.Radius, or `radius`).
export type Plate = {
	Surface: Frame,
	Lip: Frame,
	Face: Frame,
	Gradient: UIGradient,
	Gloss: Frame,
	Streak: Frame,
}
local function corner(parent: GuiObject, shape: string?, radius: number)
	if shape then
		Primitives.Round(parent)
	else
		Primitives.Corner(parent, math.max(0, radius))
	end
end
function Primitives.Plate(kit: string, shape: string?, radius: number?, line: number?, depth: number?): Plate
	local look = Theme.Look
	local width = line or look.Line
	local sink = depth or 0
	local r = radius or look.Radius
	local surface: Frame = gui("Frame", kit)
	surface.Name = "Plate"
	surface.BackgroundTransparency = 0
	corner(surface, shape, r)
	local lip: Frame = gui("Frame", kit)
	lip.Name = "Lip"
	lip.BackgroundTransparency = 0
	lip.Position = UDim2.fromOffset(width, width)
	lip.Size = UDim2.new(1, -2 * width, 1, -2 * width)
	lip.Parent = surface
	corner(lip, shape, r - width)
	local face: Frame = gui("Frame", kit)
	face.Name = "Face"
	face.BackgroundTransparency = 0
	face.BackgroundColor3 = Theme.Colour.White
	face.Size = UDim2.new(1, 0, 1, -sink)
	face.Parent = lip
	corner(face, shape, r - width)
	local gradient: UIGradient = modifier("UIGradient", face, kit)
	gradient.Rotation = 90 -- top to bottom
	local gloss = Primitives.Fill(Theme.Colour.White, look.Gloss, kit)
	gloss.Name = "Gloss"
	local side = if shape then r // 2 else look.GlossInset
	gloss.Position = UDim2.fromOffset(side, look.GlossInset)
	gloss.Size = UDim2.new(1, -2 * side, look.GlossHeight, -look.GlossInset)
	gloss.Parent = face
	corner(gloss, shape, r - width - look.GlossInset)
	local streak = Primitives.Fill(Theme.Colour.White, look.Streak, kit)
	streak.Name = "Streak"
	streak.Position = UDim2.fromScale(0.2, 0.12)
	streak.Size = UDim2.fromScale(0.26, 0.09)
	streak.Parent = face
	Primitives.Round(streak)
	return { Surface = surface, Lip = lip, Face = face, Gradient = gradient, Gloss = gloss, Streak = streak }
end

-- Paints a plate from Theme.Plates. A pressed face darkens towards its lip; zones (`glossy` false) get no gloss.
function Primitives.Paint(plate: Plate, colours: Types.Plate, pressed: boolean, glossy: boolean)
	local shade = Theme.Look.PressShade
	local face = if pressed then colours.Face:Lerp(colours.Lip, shade) else colours.Face
	local top = colours.Top or colours.Face
	if pressed then
		top = top:Lerp(colours.Lip, shade)
	end
	plate.Surface.BackgroundColor3 = colours.Line
	plate.Lip.BackgroundColor3 = colours.Lip
	plate.Gradient.Color = ColorSequence.new(top, face)
	plate.Gloss.Visible = glossy
	plate.Streak.Visible = glossy
end

return Primitives
