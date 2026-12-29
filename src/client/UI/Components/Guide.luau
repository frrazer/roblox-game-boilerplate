--!strict

-- Guide: THE tutorial overlay on a mounted screen. A card (a Notice with a Body title and a Small hint)
-- placed by Layout.Guide at the very top, centred (toasts stack under it while it shows, Guide.Watch),
-- and a gold arrow placed by Layout.Pointer beside a target key on any kit screen, clear of the other keys and
-- the touch controls. Neither takes taps. The screen decides what to show; the kit draws and places it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Layout = require(script.Parent.Parent.Layout)
local Motion = require(script.Parent.Parent.Motion)
local Notice = require(script.Parent.Notice)
local Primitives = require(script.Parent.Parent.Primitives)
local Theme = require(script.Parent.Parent.Theme)
local Types = require(script.Parent.Parent.Types)

local Guide = {}

-- Whether a guide card is shown on any screen, for the toast stack that sits under it (Layout.Toasts `guide`).
local cardShown = false
local watchers: { (boolean) -> () } = {}

local function setShown(next: boolean)
	if next == cardShown then
		return
	end
	cardShown = next
	for _, watcher in table.clone(watchers) do
		watcher(next)
	end
end

-- Calls `callback` with whether a guide card is shown, now and on every change; returns the disconnect.
function Guide.Watch(callback: (boolean) -> ()): () -> ()
	table.insert(watchers, callback)
	callback(cardShown)
	return function()
		local index = table.find(watchers, callback)
		if index then
			table.remove(watchers, index)
		end
	end
end

-- One rounded bar of the arrow, in scale of the arrow's square: centre, length, rotation. Its outline is the same
-- bar, thicker, drawn underneath: it reads on any key.
local BARS = {
	{ X = 0.42, Y = 0.5, Length = 0.78, Rotation = 0 }, -- shaft
	{ X = 0.71, Y = 0.29, Length = 0.6, Rotation = 45 }, -- head, upper
	{ X = 0.71, Y = 0.71, Length = 0.6, Rotation = -45 }, -- head, lower
}

local function bar(
	parent: GuiObject,
	spec: { X: number, Y: number, Length: number, Rotation: number },
	outline: boolean
)
	local line = if outline then Theme.Look.PointerLine else 0
	local piece = Primitives.Fill(if outline then Theme.Colour.Ink else Theme.Colour.Gold, 0, "Guide")
	piece.Name = if outline then "Outline" else "Bar"
	piece.AnchorPoint = Vector2.new(0.5, 0.5)
	piece.Position = UDim2.fromScale(spec.X, spec.Y)
	piece.Size = UDim2.new(spec.Length, line + line, 0, Theme.Space.M + line + line)
	piece.Rotation = spec.Rotation
	piece.ZIndex = if outline then Theme.ZIndex.Base else Theme.ZIndex.Content
	piece.Parent = parent
	Primitives.Round(piece)
end

function Guide.new(props: Types.GuideProps): Types.Guide
	local trove = Trove.new()
	local root = props.Root
	local s, space = Theme.Size, Theme.Space

	local layer = trove:Add(Primitives.Frame("Guide")) :: Frame
	layer.Name = "Guide"
	layer.Size = UDim2.fromScale(1, 1)
	layer.Active = false

	-- The card.
	local notice = Notice.new("GuideCard", "Guide")
	local card = notice.Slot
	card.Visible = false
	card.Parent = layer
	local width = UDim.new(1, -notice.Left - space.S)
	local title = Primitives.Label("Body", Theme.Plates.Toast, "Guide")
	title.Name = "Title"
	title.AnchorPoint = Vector2.new(0, 1)
	title.Position = UDim2.new(0, notice.Left, 0.5, 0)
	title.Size = UDim2.new(width, UDim.new(0, Theme.Text.Body))
	local text = Primitives.Label("Small", Theme.Plates.Toast, "Guide")
	text.Name = "Text"
	text.TextColor3 = Theme.Colour.Mist
	text.Position = UDim2.new(0, notice.Left, 0.5, space.XS)
	text.Size = UDim2.new(width, UDim.new(0, Theme.Text.Small))
	for _, label in { title, text } do
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Parent = notice.Face
	end

	-- The pointer: a gold arrow drawn pointing right, turned to face its target.
	local pointer = Primitives.Frame("Guide")
	pointer.Name = "GuidePointer"
	pointer.Active = false
	pointer.Visible = false
	pointer.Size = UDim2.fromOffset(s.Pointer, s.Pointer)
	pointer.Parent = layer
	local arrow = Primitives.Frame("Guide")
	arrow.Name = "Arrow"
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Position = UDim2.fromScale(0.5, 0.5)
	arrow.Size = UDim2.fromScale(1, 1)
	arrow.Parent = pointer
	local pointerPop = Primitives.Scale(arrow, "PopScale")
	for _, spec in BARS do
		bar(arrow, spec, true)
		bar(arrow, spec, false)
	end

	local fit: Types.Fit? = nil
	local shown: Types.GuideCard? = nil
	local target: GuiObject? = nil
	local avoid: { GuiObject } = {}

	-- A GuiObject's on-screen rectangle in this screen's design px.
	local function rect(object: GuiObject, current: Types.Fit): Layout.Rect
		local origin = root.Gui.AbsolutePosition
		return {
			At = (object.AbsolutePosition - origin) / current.S,
			Size = object.AbsoluteSize / current.S,
		}
	end

	local function place()
		local current = fit
		if not current then
			return
		end
		local at, size = Layout.Guide(current)
		card.Position = UDim2.fromOffset(at.X, at.Y)
		card.Size = UDim2.fromOffset(size.X, size.Y)
		if shown then
			local wide = math.max(
				Primitives.Wide(shown.Title, Theme.Text.Body),
				Primitives.Wide(shown.Text, Theme.Text.Small)
			)
			notice.Width(math.min(notice.Extent(wide), size.X))
		end
		local aim = target
		pointer.Visible = aim ~= nil
		if not aim then
			return
		end
		local blocked: { Layout.Rect } = {}
		for _, object in avoid do
			table.insert(blocked, rect(object, current))
		end
		if card.Visible then
			table.insert(blocked, { At = at, Size = size })
		end
		local spot, angle = Layout.Pointer(current, rect(aim, current), blocked)
		pointer.Position = UDim2.fromOffset(spot.X, spot.Y)
		arrow.Rotation = angle
	end

	local handle = {} :: Types.Guide
	handle.Instance = layer
	function handle.Show(_self: Types.Guide, next: Types.GuideCard?)
		local before = shown
		shown = next
		card.Visible = next ~= nil
		setShown(next ~= nil)
		if next then
			notice.Set(next.Icon, Theme.Plates.Selected)
			Primitives.Say(title, next.Title)
			Primitives.Say(text, next.Text)
			if not before or before.Title ~= next.Title then
				notice.Enter()
			end
		end
		place()
	end
	function handle.Point(_self: Types.Guide, next: GuiObject?, others: { GuiObject }?)
		local before = target
		target = next
		avoid = others or {}
		place()
		if next and next ~= before then
			Motion.Pop(pointerPop)
		end
	end
	function handle.Destroy(_self: Types.Guide)
		if card.Visible then
			setShown(false)
		end
		trove:Destroy()
	end
	layer.Parent = root.Frame
	root:OnFit(function(next: Types.Fit)
		fit = next
		place()
	end)
	return handle
end

return Guide
