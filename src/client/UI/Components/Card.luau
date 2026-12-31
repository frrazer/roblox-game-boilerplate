--!strict

-- Card: one thing of a collection, shown big: its name on a band, its object (an icon, or a 3D model) bursting out of a
-- backdrop in its rarity's colour, and a price or a short line on the band at its foot. A tap selects it (a white frame);
-- what can be done with it is the menu footer's one main key. The Shell sizes it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Motion = require(script.Parent.Parent.Motion)
local Primitives = require(script.Parent.Parent.Primitives)
local Theme = require(script.Parent.Parent.Theme)
local Types = require(script.Parent.Parent.Types)

local Card = {}

function Card.new(props: Types.CardProps, onSelect: (name: string) -> ()): Types.Card
	local trove = Trove.new()
	local s, look, space, layer = Theme.Size, Theme.Look, Theme.Space, Theme.ZIndex
	local words = Theme.Plates.Card
	local sides = look.Frame + look.Frame
	local name = props.Name

	local root = trove:Add(Primitives.Hit("Card")) :: ImageButton
	root.Name = name
	local body = Primitives.Frame("Card")
	body.Name = "Body"
	body.AnchorPoint = Vector2.new(0.5, 0.5)
	body.Parent = root
	local press = Primitives.Scale(body, "PressScale")

	-- Back to front: the backdrop, the bands, the frame over their edges, then what they hold.
	local backdrop = Primitives.Art(Theme.Art.Rare, "Card")
	backdrop.Name = "Backdrop"
	backdrop.Position = UDim2.fromOffset(look.Frame, look.Frame)
	backdrop.Size = UDim2.new(1, -sides, 1, -look.Frame - look.FrameFoot)
	backdrop.Parent = body
	local head = Primitives.Fill(Theme.Colour.Ink, 0, "Card")
	head.Name = "Head"
	head.Position = backdrop.Position
	head.Parent = body
	local foot = Primitives.Fill(Theme.Colour.Ink, 0, "Card")
	foot.Name = "Foot"
	foot.AnchorPoint = Vector2.new(0, 1)
	foot.Position = UDim2.new(0, look.Frame, 1, -look.FrameFoot)
	foot.Parent = body
	local frame = Primitives.Art(Theme.Art.Frame, "Card")
	frame.Name = "Frame"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.ZIndex = layer.Base + 1
	frame.Parent = body

	local art = Primitives.Lifted("Card")
	art.Frame.AnchorPoint = Vector2.new(0.5, 0.5)
	art.Frame.ZIndex = layer.Content
	art.Frame.Parent = body
	local portrait: ViewportFrame? = nil

	local title = Primitives.Label("Key", words, "Card")
	title.Name = "Title"
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.Position = backdrop.Position
	title.ZIndex = layer.Content + 1
	title.Parent = body
	-- The foot's line: a price (coin, old price, price) or a short text.
	local line = Primitives.Frame("Card")
	line.Name = "Line"
	line.AnchorPoint = Vector2.new(0, 1)
	line.Position = UDim2.new(0, 0, 1, -look.FrameFoot)
	line.ZIndex = layer.Content + 1
	line.Parent = body
	local list = Primitives.List(line, false, space.XS)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	local coin = Primitives.Icon("Coin", s.CardText, "Card")
	coin.Name = "Coin"
	coin.LayoutOrder = 1
	coin.Parent = line
	local was = Primitives.Label("Key", words, "Card")
	was.Name = "Was"
	was.TextColor3 = Theme.Colour.Mist
	was.LayoutOrder = 2
	local strike = Primitives.Icon("Strike", 0, "Card")
	strike.Name = "Strike"
	strike.ScaleType = Enum.ScaleType.Stretch
	strike.AnchorPoint = Vector2.new(0.5, 0.5)
	strike.Position = UDim2.fromScale(0.5, 0.42)
	strike.Size = UDim2.fromScale(1.5, 0.4)
	strike.ZIndex = layer.Overlay
	strike.Parent = was
	local text = Primitives.Label("Key", words, "Card")
	text.Name = "Text"
	text.LayoutOrder = 3
	for _, label in { was, text } do
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.fromScale(0, 1)
		label.Parent = line
	end

	local seal = Primitives.Art(Theme.Art.Seal, "Card")
	seal.Name = "Tag"
	seal.AnchorPoint = Vector2.new(0.5, 0.5)
	seal.ZIndex = layer.Overlay
	seal.Parent = body
	local sealText = Primitives.Label("Small", words, "Card")
	sealText.Name = "Label"
	sealText.TextXAlignment = Enum.TextXAlignment.Center
	sealText.Size = UDim2.fromScale(1, 0.94)
	sealText.Parent = seal
	local mark = Primitives.Icon("Check", s.Mark, "Card")
	mark.Name = "Mark"
	mark.ZIndex = layer.Overlay
	mark.Parent = body

	-- Over the card's top: how long it lasts, and a flag.
	local timer = Primitives.Art(Theme.Art.Timer, "Card")
	timer.Name = "Timer"
	timer.Position = UDim2.fromOffset(space.XS, -s.Timer)
	timer.Size = UDim2.fromOffset(s.TimerWidth, s.Timer + space.XS)
	timer.ZIndex = 0
	timer.Parent = body
	local left = Primitives.Label("Small", words, "Card")
	left.Name = "Left"
	left.TextXAlignment = Enum.TextXAlignment.Center
	left.Size = UDim2.new(1, -space.XS, 0, s.Timer)
	left.Parent = timer
	local flag = Primitives.Plate("Card", Theme.Plates.Flag)
	flag.Surface.Name = "Ribbon"
	flag.Surface.ZIndex = layer.Overlay
	flag.Surface.Parent = body
	local flagText = Primitives.Label("Small", Theme.Plates.Flag, "Card")
	flagText.Name = "Label"
	flagText.TextXAlignment = Enum.TextXAlignment.Center
	flagText.Size = UDim2.new(1, -space.S, 1, 0)
	flagText.Parent = flag.Face

	local current = props
	local held = false
	local function render()
		local hero = current.Hero == true
		local big = hero or (current.Height or 0) >= s.Big
		local dark = current.Dim or current.Done
		local tone = (Theme.Tone :: any)[current.Tone or "Rare"]
		local strip = if dark then Theme.Colour.DoneStrip else tone.Strip
		local above = if current.Timer then s.Timer else 0
		local middle = above / 2
		body.Position = UDim2.new(0.5, 0, 0.5, middle)
		body.Size = UDim2.new(1, 0, 1, -above)
		-- A white frame goes round the card.
		local grown = if current.Selected then sides else 0
		Primitives.Dress(frame, if current.Selected then Theme.Art.FrameOn else Theme.Art.Frame)
		frame.Size = UDim2.new(1, grown, 1, grown)
		Primitives.Dress(backdrop, tone.Art)
		backdrop.ImageColor3 = if dark
			then Theme.Colour.Done
			elseif held then Theme.Colour.Pressed
			else Theme.Colour.White

		local over = if not current.Title
			then 0
			elseif hero then s.HeroName
			elseif current.Wrap then s.CardNames
			elseif big then s.BigName
			else s.CardName
		head.Visible, title.Visible = over > 0, over > 0
		head.BackgroundColor3 = strip
		head.Size = UDim2.new(1, -sides, 0, over)
		Primitives.Say(title, current.Title or "")
		title.Size = head.Size
		title.TextWrapped = current.Wrap == true
		-- A long line in smaller letters.
		local function fit(words: string, role: Types.TextRole): Types.TextRole
			for _, smaller: Types.TextRole in { "Key", "Small" } :: { Types.TextRole } do
				if current.Width and Primitives.Wide(words, Theme.Text[role]) + space.M > current.Width then
					role = smaller
				end
			end
			return role
		end
		local name: Types.TextRole = if hero
			then "Head"
			elseif big and not current.Wrap then "Key"
			else "Small"
		Primitives.Size(
			title,
			Theme.Text[if current.Wrap and not hero then name else fit(current.Title or "", name)]
		)

		local said = current.Price or current.Text
		local under = if not said then 0 elseif hero then s.HeroText elseif big then s.BigText else s.CardText
		foot.Visible, line.Visible = under > 0, under > 0
		foot.BackgroundColor3 = strip
		foot.Size = UDim2.new(1, -sides, 0, under)
		line.Size = UDim2.new(1, 0, 0, under)
		Primitives.Say(text, said or "")
		local role: Types.TextRole = if hero then "Head" elseif big then "Body" else "Key"
		if not current.Price then
			role = fit(said or "", role)
		end
		Primitives.Size(text, Theme.Text[role])
		Primitives.Size(was, Theme.Text[if hero then "Body" else "Key" :: Types.TextRole])
		coin.Visible = current.Price ~= nil
		coin.Size = UDim2.fromOffset(under, under)
		was.Visible = current.Was ~= nil
		Primitives.Say(was, current.Was or "")

		-- The object: larger than the room between the bands, out over the frame.
		local from, to = look.Frame + over, look.FrameFoot + under
		local centre = (from - to) / 2
		art.Frame.Position = UDim2.new(0.5, 0, 0.5, centre)
		art.Frame.Size = UDim2.new(look.Bulge, -sides * look.Bulge, look.Bulge, -(from + to) * look.Bulge)
		if current.Model and not portrait then
			local made = Primitives.Portrait(current.Model(), "Card")
			made.AnchorPoint = art.Frame.AnchorPoint
			made.ZIndex = layer.Content
			made.Parent = body
			portrait = made
		end
		art.Frame.Visible = portrait == nil
		art.Set(current.Icon or "Star", if dark then Theme.Colour.Done else nil)
		if portrait then
			portrait.Position, portrait.Size = art.Frame.Position, art.Frame.Size
			portrait.ImageColor3 = if dark then Theme.Colour.Done else Theme.Colour.White
		end

		local round = if hero then s.Seal.Y else s.Seal.X
		seal.Visible = current.Tag ~= nil
		seal.Size = UDim2.fromOffset(round, round)
		local half = round / 2
		seal.Position = UDim2.new(1, space.S - half, 1, -to - space.S)
		Primitives.Say(sealText, current.Tag or "")
		Primitives.Size(sealText, Theme.Text[if hero then "Key" else "Small" :: Types.TextRole])

		timer.Visible = current.Timer ~= nil
		Primitives.Say(left, current.Timer or "")
		flag.Surface.Visible = current.Ribbon ~= nil
		Primitives.Say(flagText, current.Ribbon or "")
		local wide = Primitives.Wide(current.Ribbon or "", Theme.Text.Small) + space.M + space.S
		flag.Surface.Size = UDim2.fromOffset(math.max(s.Flag.X, wide), s.Flag.Y)
		if current.Timer then
			-- Right after the countdown.
			flag.Surface.Position = UDim2.fromOffset(s.TimerWidth, -s.Flag.Y)
		else
			flag.Surface.Position = UDim2.fromOffset(-sides, -s.FlagLift)
		end

		-- Done: a check over the dark art. Mark: a small sign in the corner over the foot's band.
		mark.Visible = current.Done == true or current.Mark ~= nil
		mark.Image = Primitives.IconId(if current.Done then "Check" else current.Mark or "Check")
		if current.Done then
			mark.AnchorPoint = Vector2.new(0.5, 0.5)
			mark.Position = UDim2.new(0.5, 0, 0.5, centre)
			mark.Size = UDim2.fromOffset(s.Done, s.Done)
		else
			local side = if current.Mark == "Lock" then s.Lock else s.Mark
			mark.AnchorPoint = Vector2.new(1, 1)
			mark.Position = UDim2.new(1, -space.XS, 1, -to + space.XS)
			mark.Size = UDim2.fromOffset(side, side)
		end
	end
	Motion.Press(trove, root, press, function(down: boolean)
		held = down
		render()
	end)
	Primitives.On(trove, root, "Activated", function()
		onSelect(name)
	end)
	render()

	local handle = {} :: Types.Card
	handle.Instance = root
	function handle.Update(_self: Types.Card, next: Types.CardProps)
		current = next
		render()
	end
	function handle.Destroy(_self: Types.Card)
		trove:Destroy()
	end
	return handle
end

return Card
