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

-- A kit screen: inside the device safe area (never under the notch) on a Theme.Layer, and clear of the Roblox top bar
-- unless it is over the HUD: a menu's header and the notifications sit level with Roblox's own buttons, and a menu's
-- colours reach the screen edges. With
-- one full-size root Frame that carries the kit scale. The caller parents it.
function Primitives.Screen(name: string, layer: number): (ScreenGui, Frame, UIScale)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = if layer > Theme.Layer.Hud
		then Enum.ScreenInsets.DeviceSafeInsets
		else Enum.ScreenInsets.CoreUISafeInsets
	gui.ClipToDeviceSafeArea = false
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

-- A solid colour frame.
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

function Primitives.Round(parent: GuiObject): UICorner
	local corner: UICorner = modifier("UICorner", parent, "Corner")
	corner.CornerRadius = UDim.new(0.5, 0)
	return corner
end

function Primitives.Scale(parent: GuiObject, name: string): UIScale
	return modifier("UIScale", parent, "Scale", name)
end

-- A list layout in LayoutOrder.
function Primitives.List(parent: GuiObject, vertical: boolean, gap: number): UIListLayout
	local list: UIListLayout = modifier("UIListLayout", parent, "List")
	list.FillDirection = if vertical then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, gap)
	return list
end

-- What each label says as the game wrote it: said again when the player's language arrives (Speak).
local said: { [TextLabel]: string } = setmetatable({}, { __mode = "k" }) :: any
local speak: (string) -> string = string.upper

-- How `text` reads on screen now: in the player's language, in capitals.
function Primitives.Spoken(text: string): string
	return speak(text)
end

-- How much wider than a common letter the wide ones are, measured in the engine; the narrow ones count as common.
local BROAD = { W = 0.7, M = 0.5, N = 0.3, A = 0.2, C = 0.2, D = 0.2, G = 0.2, O = 0.2, Q = 0.2 }

-- About how wide `text` reads at a text size, before it is on screen.
function Primitives.Wide(text: string, size: number): number
	local words = speak(text)
	local letters = utf8.len(words) or 0
	for letter in string.gmatch(string.upper(words), "%u") do
		letters += BROAD[letter] or 0
	end
	return letters * Theme.Size.Letter * size / Theme.Text.Small
end

-- THE way to set a label's words. The font has capitals only.
function Primitives.Say(label: TextLabel, text: string)
	said[label] = text
	label.Text = speak(text)
end

-- How words are shown: translated and in capitals (UIController). Changes those on screen.
function Primitives.Speak(how: (string) -> string)
	speak = how
	for label, text in said do
		label.Text = speak(text)
	end
end

-- Sizes a label's words, with their outline, shadow and place in the line.
function Primitives.Size(label: TextLabel, size: number)
	local look, parts = Theme.Look, label :: any
	label.TextSize = size
	parts.TextLine.Thickness = size * look.TextLine
	parts.TextPad.PaddingTop = UDim.new(0, size * look.TextNudge)
	local shadow = label:FindFirstChild("TextShadow") :: any
	if shadow then
		shadow.Offset = UDim2.fromOffset(0, size * look.TextDrop)
	end
end

-- Text in a Theme role, coloured for the plate it sits on and outlined.
function Primitives.Label(role: Types.TextRole, plate: Types.Plate, kit: string): TextLabel
	local label: TextLabel = gui("TextLabel", kit)
	label.FontFace = if role == "Title" then Theme.Font.Display else Theme.Font.Body
	label.TextScaled = false
	label.TextWrapped = false
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.AutoLocalize = false
	label.Text = ""
	local stroke: UIStroke = modifier("UIStroke", label, kit, "TextLine")
	stroke.Color = Theme.Colour.Ink
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	pcall(function() -- the class is not in the headless tests
		local made: any = modifier("UIShadow", label, kit, "TextShadow")
		made.Mode = (Enum :: any).ApplyShadowMode.Text
		made.BlurRadius = UDim.new(0, 0)
		made.Color = Theme.Colour.Ink
		made.Transparency = 0
	end)
	modifier("UIPadding", label, kit, "TextPad")
	Primitives.Size(label, Theme.Text[role])
	label.TextColor3 = plate.Text
	return label
end

-- A one-line text field in the Body role; a tap empties it.
function Primitives.Input(plate: Types.Plate, kit: string): TextBox
	local box: TextBox = gui("TextBox", kit)
	box.FontFace = Theme.Font.Body
	box.TextSize = Theme.Text.Body
	box.TextColor3 = plate.Text
	box.PlaceholderColor3 = Theme.Colour.Muted
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.TextTruncate = Enum.TextTruncate.AtEnd
	box.ClearTextOnFocus = true
	box.Text = ""
	return box
end

-- A Theme.Icon name, or an image id from a feature's own data (a catalog item's Icon).
function Primitives.IconId(name: string): string
	local id = (Theme.Icon :: any)[name]
	if not id and string.find(name, "rbxasset", 1, true) == 1 then
		return name
	end
	assert(type(id) == "string", `unknown icon {name}`)
	return id
end

-- An icon, square, fitted.
function Primitives.Icon(name: string, size: number, kit: string): ImageLabel
	local image: ImageLabel = gui("ImageLabel", kit)
	image.Name = "Icon"
	image.Image = Primitives.IconId(name)
	image.ScaleType = Enum.ScaleType.Fit
	image.Size = UDim2.fromOffset(size, size)
	return image
end

-- A leaning plate is three pieces of its image, each as tall as the plate: the ends keep their width, so the lean stays
-- straight at any size (a nine-slice would break it).
local PIECES = { "Middle", "Left", "Right" }
local function lean(image: ImageLabel, art: Types.Art, width: number)
	local slice = art.Slice :: Rect
	local scale, high = Theme.Look.Slice, slice.Max.Y
	local left, right = slice.Min.X, width - slice.Max.X
	-- Where each piece starts and how wide it is in the image; the middle reaches a hair under both ends.
	local from = { Left = 0, Middle = left, Right = slice.Max.X }
	local wide = { Left = left, Middle = slice.Max.X - left, Right = right }
	for order, name in PIECES do
		local piece = image:FindFirstChild(name) :: ImageLabel?
		if not piece then
			local made: ImageLabel = gui("ImageLabel", image:GetAttribute("Kit") :: string)
			made.Name = name
			made.ZIndex = if order == 1 then -1 else 0
			made.ScaleType = Enum.ScaleType.Stretch
			made.Parent = image
			piece = made
		end
		local shown = piece :: ImageLabel
		shown.Image = art.Image
		shown.ImageRectOffset = Vector2.new(from[name], 0)
		shown.ImageRectSize = Vector2.new(wide[name], high)
	end
	local parts = image :: any
	parts.Left.Size = UDim2.new(0, left * scale, 1, 0)
	parts.Right.AnchorPoint = Vector2.new(1, 0)
	parts.Right.Position = UDim2.fromScale(1, 0)
	parts.Right.Size = UDim2.new(0, right * scale, 1, 0)
	parts.Middle.Position = UDim2.fromOffset(left * scale - 0.5, 0)
	parts.Middle.Size = UDim2.new(1, -(left + right) * scale + 1, 1, 0)
end

-- Tints painted art, pieces included.
function Primitives.Tint(image: ImageLabel, colour: Color3)
	image.ImageColor3 = colour
	for _, name in PIECES do
		local piece = image:FindFirstChild(name)
		if piece then
			(piece :: ImageLabel).ImageColor3 = colour
		end
	end
end

-- Painted art (Theme.Art) filling its frame: a leaning plate, a nine-slice, or cropped to the frame.
function Primitives.Dress(image: ImageLabel, art: Types.Art)
	if art.Width then
		lean(image, art, art.Width)
		return
	end
	image.Image = art.Image
	if art.Slice then
		image.ScaleType = Enum.ScaleType.Slice
		image.SliceCenter = art.Slice
		image.SliceScale = Theme.Look.Slice
	else
		image.ScaleType = Enum.ScaleType.Crop
	end
end

function Primitives.Art(art: Types.Art, kit: string): ImageLabel
	local image: ImageLabel = gui("ImageLabel", kit)
	image.Size = UDim2.fromScale(1, 1)
	Primitives.Dress(image, art)
	return image
end

-- An icon that casts a shadow, in a square or any frame it fits in: move and size the frame, change it with Set.
export type Lifted = { Frame: Frame, Set: (name: string, tint: Color3?) -> () }
function Primitives.Lifted(kit: string): Lifted
	local frame: Frame = gui("Frame", kit)
	frame.Name = "Art"
	local shadow = Primitives.Icon("Star", 0, kit)
	shadow.Name = "Shadow"
	shadow.Size = UDim2.fromScale(1, 1)
	shadow.Position = UDim2.fromOffset(0, Theme.Look.ShadowDrop)
	shadow.ImageColor3 = Theme.Colour.Ink
	shadow.ImageTransparency = Theme.Look.Shadow
	shadow.Parent = frame
	local icon = Primitives.Icon("Star", 0, kit)
	icon.Size = UDim2.fromScale(1, 1)
	icon.ZIndex = Theme.ZIndex.Content
	icon.Parent = frame
	return {
		Frame = frame,
		Set = function(name: string, tint: Color3?)
			local id = Primitives.IconId(name)
			icon.Image, shadow.Image = id, id
			icon.ImageColor3 = tint or Theme.Colour.White
		end,
	}
end

-- A 3D model as an icon, seen from the front, slightly above and to the side. Takes the model over.
function Primitives.Portrait(model: Model, kit: string): ViewportFrame
	local view: ViewportFrame = gui("ViewportFrame", kit)
	view.Name = "Portrait"
	view.Ambient = Theme.Colour.White
	view.LightColor = Theme.Colour.White
	view.LightDirection = Vector3.new(1, -1, 1)
	local frame, size = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 20
	-- Far enough for the whole diagonal, whatever way the model is turned.
	local distance = size.Magnitude / 2 / math.sin(math.rad(camera.FieldOfView / 2))
	camera.CFrame =
		CFrame.lookAt(frame.Position + Vector3.new(-0.45, 0.25, -1).Unit * distance, frame.Position)
	camera.Parent = view
	model.Parent = view
	view.CurrentCamera = camera
	return view
end

-- THE plate: one painted face (Theme.Plates). Everything drawn on it goes in Face, the plate less its lip, so it stays
-- centred on what the eye takes for the key.
function Primitives.Plate(kit: string, colours: Types.Plate): Types.Plated
	local surface = Primitives.Art(colours.Art, kit)
	surface.Name = "Plate"
	surface.ZIndex = Theme.ZIndex.Base
	local face: Frame = gui("Frame", kit)
	face.Name = "Face"
	face.Parent = surface
	local plate = { Surface = surface, Face = face }
	Primitives.Paint(plate, colours)
	return plate
end

-- Repaints a plate; a pressed one darkens.
function Primitives.Paint(plate: Types.Plated, colours: Types.Plate, pressed: boolean?)
	Primitives.Dress(plate.Surface, colours.Art)
	Primitives.Tint(plate.Surface, if pressed then Theme.Colour.Pressed else Theme.Colour.White)
	plate.Face.Size = UDim2.fromScale(1, 1 - colours.Art.Lip)
end

return Primitives
