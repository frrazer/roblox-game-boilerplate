--!strict

-- A red corner badge (SALE, a count): a small tilted pill straddling a control's top-right corner.
local Primitives = require(script.Parent.Parent.Primitives)
local Theme = require(script.Parent.Parent.Theme)

local Badge = {}

-- Adds a hidden badge to `parent`; the returned setter shows it with a text, or hides it with nil.
function Badge.Corner(parent: GuiObject): (Frame, (text: string?) -> ())
	local size = Theme.Size
	local root = Primitives.Frame("Badge")
	root.Name = "Badge"
	root.AnchorPoint = Vector2.new(1, 0)
	root.Position = UDim2.new(1, size.BadgeOut, 0, -size.BadgeOut)
	root.Size = UDim2.fromOffset(size.BadgeMin, size.Badge)
	root.Rotation = size.BadgeTilt
	root.ZIndex = Theme.ZIndex.Overlay
	root.Visible = false
	local plate = Primitives.Plate("Badge", "Pill")
	plate.Surface.Size = UDim2.fromScale(1, 1)
	plate.Surface.ZIndex = Theme.ZIndex.Base
	Primitives.Paint(plate, Theme.Plates.Red, false, false)
	plate.Surface.Parent = root
	local label = Primitives.Label("Badge", Theme.Plates.Red, "Badge")
	label.Name = "Label"
	label.Size = UDim2.fromScale(1, 1)
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.ZIndex = Theme.ZIndex.Content
	label.Parent = root
	root.Parent = parent
	return root, function(text: string?)
		root.Visible = text ~= nil
		label.Text = text or ""
	end
end

return Badge
