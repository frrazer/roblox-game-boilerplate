--!strict

-- Row: one wide plate of a menu: an icon on the bright block at its end, a title with a line or a progress bar under it (or a text field),
-- and at the right a value ("+40") or its keys; a gold edge when something waits to be claimed. The Shell
-- sizes it: its content stays centred at any height.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Button = require(script.Parent.Button)
local Primitives = require(script.Parent.Parent.Primitives)
local Theme = require(script.Parent.Parent.Theme)
local Types = require(script.Parent.Parent.Types)

local Row = {}

function Row.new(props: Types.RowProps): Types.Row
	local trove = Trove.new()
	local current: Types.RowProps = props
	local s, space = Theme.Size, Theme.Space
	local colours = Theme.Plates.Card

	local root = trove:Add(Primitives.Frame("Row")) :: Frame
	root.Name = current.Name
	local plate = Primitives.Plate("Row", colours)
	plate.Surface.Parent = root
	local face = plate.Face

	local tile = Primitives.Plate("Row", Theme.Plates.Tile)
	tile.Surface.Name = "Tile"
	tile.Surface.Parent = face
	local icon = Primitives.Lifted("Row")
	icon.Frame.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Frame.Position = UDim2.fromScale(0.5, 0.5)
	icon.Frame.Size = UDim2.new(1, -space.XS, 1, space.XS)
	icon.Frame.Parent = tile.Face
	local title = Primitives.Label("Body", colours, "Row")
	title.Name = "Title"
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = face
	local text = Primitives.Label("Small", colours, "Row")
	text.Name = "Text"
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextColor3 = Theme.Colour.Mist
	text.Parent = face

	local bar = Primitives.Art(Theme.Art.Track, "Row")
	bar.Name = "Progress"
	bar.Parent = face
	local fill = Primitives.Art(Theme.Art.Fill, "Row")
	fill.Name = "Fill"
	fill.Position = UDim2.fromOffset(s.BarInset, s.BarInset)
	fill.Parent = bar
	local barText = Primitives.Label("Small", colours, "Row")
	barText.Name = "Label"
	barText.TextXAlignment = Enum.TextXAlignment.Center
	barText.Size = UDim2.fromScale(1, 1)
	barText.ZIndex = Theme.ZIndex.Content
	barText.Parent = bar

	local worth = Primitives.Frame("Row")
	worth.Name = "Worth"
	worth.AnchorPoint = Vector2.new(1, 0.5)
	worth.Parent = face
	local value = Primitives.Label("Head", Theme.Plates.Pill, "Row")
	value.Name = "Value"
	value.TextXAlignment = Enum.TextXAlignment.Left
	value.TextColor3 = Theme.Colour.Gold
	value.Parent = worth
	local valueIcon = Primitives.Icon("Coin", s.ButtonIcon, "Row")
	valueIcon.Name = "ValueIcon"
	valueIcon.AnchorPoint = Vector2.new(0, 0.5)
	valueIcon.Position = UDim2.fromScale(0, 0.5)
	valueIcon.Parent = worth

	local input: { Field: Types.Plated, Box: TextBox }? = nil
	local function field(): { Field: Types.Plated, Box: TextBox }
		local made = Primitives.Plate("Row", Theme.Plates.Off)
		made.Surface.Name = "Input"
		made.Surface.AnchorPoint = Vector2.new(0, 0.5)
		made.Surface.Parent = face
		local box = Primitives.Input(Theme.Plates.Pill, "Row")
		box.Name = "Box"
		box.Position = UDim2.fromOffset(space.M, 0)
		box.Size = UDim2.new(1, -space.M - space.M, 1, 0)
		box.Parent = made.Face
		return { Field = made, Box = box }
	end

	local keys: { Types.Button } = {}
	local function render()
		root.LayoutOrder = current.LayoutOrder or 0
		Primitives.Paint(plate, if current.Ready then Theme.Plates.Ready else colours)
		-- The icon's block: the row's whole end, square while it is not too tall.
		local side = math.min((current.Height or Theme.Menu.Row.Least) + space.S, s.RowIcon)
		tile.Surface.Visible = current.Icon ~= nil
		tile.Surface.Size = UDim2.new(0, side, 1, 0)
		if current.Icon then
			icon.Set(current.Icon)
		end
		local left = if current.Icon then side + space.M else space.M + space.S

		-- The right end, laid out from the edge inwards.
		local right = space.M
		local wanted: { Types.ButtonProps } = current.Keys
			or (if current.Action then { current.Action } else {})
		for index = #keys, #wanted + 1, -1 do
			keys[index]:Destroy()
			keys[index] = nil
		end
		for index = #wanted, 1, -1 do
			local given = table.clone(wanted[index])
			local click = given.OnClick
			given.OnClick = function()
				if click then
					click(if input then input.Box.Text else "")
				end
			end
			local key = keys[index] or Button.new(given)
			if keys[index] then
				key:Update(given)
			else
				key.Instance.AnchorPoint = Vector2.new(1, 0.5)
				key.Instance.Parent = face
				keys[index] = key
			end
			key.Instance.Position = UDim2.new(1, -right, 0.5, 0)
			right += key.Instance.Size.X.Offset + space.XS
		end
		worth.Visible = current.Value ~= nil
		Primitives.Say(value, current.Value or "")
		valueIcon.Visible = current.ValueIcon ~= nil
		if current.Value then
			local iconRoom = if current.ValueIcon then s.ButtonIcon + space.XS else 0
			value.Position = UDim2.fromOffset(iconRoom, 0)
			value.Size = UDim2.new(1, -iconRoom, 1, 0)
			if current.ValueIcon then
				valueIcon.Image = Primitives.IconId(current.ValueIcon)
			end
			worth.Position = UDim2.new(1, -right, 0.5, 0)
			worth.Size = UDim2.fromOffset(s.RowValue, s.Tap)
			right += s.RowValue
		end

		-- The middle: the title and what is under it, centred together.
		local progress = current.Progress
		local under = if progress then s.Bar elseif current.Text then Theme.Text.Small else 0
		local gap = if under > 0 then space.XS else 0
		local top = -(Theme.Text.Body + gap + under) / 2
		local width = UDim.new(1, -left - right - space.S)
		title.Visible = current.Input == nil
		Primitives.Say(title, current.Title)
		-- A title alone may take two lines.
		local alone = under == 0
		local tall = if alone then UDim.new(1, 0) else UDim.new(0, Theme.Text.Body)
		title.TextWrapped = alone
		title.Position = if alone then UDim2.fromOffset(left, 0) else UDim2.new(0, left, 0.5, top)
		title.Size = UDim2.new(width, tall)
		local below = UDim2.new(0, left, 0.5, top + Theme.Text.Body + gap)
		text.Visible = current.Text ~= nil and progress == nil and current.Input == nil
		Primitives.Say(text, current.Text or "")
		text.Position = below
		text.Size = UDim2.new(width, UDim.new(0, Theme.Text.Small))
		bar.Visible = progress ~= nil
		if progress then
			bar.Position = below
			bar.Size = UDim2.new(width, UDim.new(0, s.Bar))
			fill.Visible = progress.Share > 0
			local inset = s.BarInset + s.BarInset
			local share = math.clamp(progress.Share, 0, 1)
			fill.Size = UDim2.new(share, -inset * share, 1, -inset)
			Primitives.Say(barText, progress.Text)
		end
		if current.Input then
			local made = input or field()
			input = made
			made.Box.PlaceholderText = current.Input.Placeholder
			made.Field.Surface.Position = UDim2.new(0, left, 0.5, 0)
			made.Field.Surface.Size = UDim2.new(width, UDim.new(0, s.Tap))
		elseif input then
			input.Field.Surface:Destroy()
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
		for _, key in keys do
			key:Destroy()
		end
		trove:Destroy()
	end
	return handle
end

return Row
