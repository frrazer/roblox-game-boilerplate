--!strict

-- Row: one line of a menu body: an icon, a Body title with an optional Small line under it (or a text field), and
-- one trailing key on the right. A white card on the cream panel (no outline).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Button = require(script.Parent.Button)
local Primitives = require(script.Parent.Parent.Primitives)
local Theme = require(script.Parent.Parent.Theme)
local Types = require(script.Parent.Parent.Types)

local Row = {}

function Row.new(props: Types.RowProps): Types.Row
	local trove = Trove.new()
	local current: Types.RowProps = table.clone(props)
	local s, space = Theme.Size, Theme.Space
	local card = Theme.Plates.Cream

	local root = trove:Add(Primitives.Frame("Row")) :: Frame
	root.Name = current.Name
	root.Size = UDim2.new(1, 0, 0, s.Row)
	local face = Primitives.Fill(Theme.Colour.White, 0, "Row")
	face.Name = "Face"
	face.Size = UDim2.fromScale(1, 1)
	face.Parent = root
	Primitives.Corner(face, Theme.Look.Radius)

	local icon = Primitives.Icon("Star", s.RowIcon, "Row")
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, space.M, 0.5, 0)
	icon.ZIndex = Theme.ZIndex.Content
	icon.Parent = root
	local title = Primitives.Label("Body", card, "Row")
	title.Name = "Title"
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = Theme.ZIndex.Content
	title.Parent = root
	local text = Primitives.Label("Small", card, "Row")
	text.Name = "Text"
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextTransparency = Theme.Look.DisabledIcon
	text.ZIndex = Theme.ZIndex.Content
	text.Parent = root

	local input: { Plate: Frame, Box: TextBox }? = nil
	local function field(): { Plate: Frame, Box: TextBox }
		local colours = Theme.Plates.Display
		local plate = Primitives.Plate("Row", "Pill")
		plate.Surface.Name = "Input"
		plate.Surface.AnchorPoint = Vector2.new(0, 0.5)
		plate.Surface.ZIndex = Theme.ZIndex.Content
		Primitives.Paint(plate, colours, false, false)
		plate.Surface.Parent = root
		local box = Primitives.Input(colours, "Row")
		box.Name = "Box"
		box.Size = UDim2.fromScale(1, 1)
		box.ZIndex = Theme.ZIndex.Content
		box.Parent = plate.Surface
		return { Plate = plate.Surface, Box = box }
	end

	local action: Types.Button? = nil
	local function render()
		root.LayoutOrder = current.LayoutOrder or 0
		icon.Visible = current.Icon ~= nil
		if current.Icon then
			Primitives.SetIcon(icon, current.Icon)
		end
		local left = if current.Icon then space.M + s.RowIcon + space.S else space.M
		local right = space.M
		if current.Action then
			local props = table.clone(current.Action)
			props.Size = props.Size or "M"
			local click = props.OnClick
			props.OnClick = function()
				if click then
					click(if input then input.Box.Text else "")
				end
			end
			if action then
				action:Update(props)
			else
				local made = Button.new(props)
				made.Instance.AnchorPoint = Vector2.new(1, 0.5)
				made.Instance.Position = UDim2.new(1, -space.S, 0.5, 0)
				made.Instance.Parent = root
				action = made
			end
			right += Button.Extent(props.Size :: Types.ButtonSize).X
		elseif action then
			action:Destroy()
			action = nil
		end
		title.Text = current.Title
		text.Text = current.Text or ""
		title.Visible = current.Input == nil
		text.Visible = current.Text ~= nil and current.Input == nil
		local width = UDim.new(1, -left - right)
		-- With a second line the title sits just above the middle and the line just under it.
		title.AnchorPoint = Vector2.new(0, if current.Text then 1 else 0.5)
		title.Position = UDim2.new(0, left, 0.5, 0)
		title.Size = UDim2.new(width, UDim.new(0, Theme.Text.Body))
		text.Position = UDim2.new(0, left, 0.5, space.XS)
		text.Size = UDim2.new(width, UDim.new(0, Theme.Text.Small))
		if current.Input then
			local made = input or field()
			input = made
			made.Box.PlaceholderText = current.Input.Placeholder
			made.Plate.Position = UDim2.new(0, left, 0.5, 0)
			made.Plate.Size = UDim2.new(width, UDim.new(0, s.Tap))
		elseif input then
			input.Plate:Destroy()
			input = nil
		end
	end
	render()

	local handle = {} :: Types.Row
	handle.Instance = root
	function handle.Update(_self: Types.Row, next: Types.RowProps)
		current = next
		render()
	end
	function handle.Destroy(_self: Types.Row)
		if action then
			action:Destroy()
		end
		trove:Destroy()
	end
	return handle
end

return Row
