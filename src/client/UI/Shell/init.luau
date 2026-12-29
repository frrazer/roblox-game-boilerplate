--!strict

-- THE menu shell: a modal screen is data only. The kit draws a warm scrim, the cream panel (one thick cocoa
-- outline and a hard drop edge, Layout.Panel: the full safe-area height on a phone, clear of the notch and Jump
-- button), a coloured title band with its icon, the white title and the red close key, a tab strip when there are two
-- tabs or more, and a scrolling body of Rows. Render(content) shows a whole new state: rows are matched by Name, so
-- the ones that stay keep their instance (and the text being typed in them).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Button = require(script.Parent.Components.Button)
local Layout = require(script.Parent.Layout)
local Motion = require(script.Parent.Motion)
local Primitives = require(script.Parent.Primitives)
local Row = require(script.Parent.Components.Row)
local Scale = require(script.Parent.Scale)
local Theme = require(script.Parent.Theme)
local Types = require(script.Parent.Types)

local Shell = {}

function Shell.new(props: Types.ShellProps): Types.Shell
	local trove = Trove.new()
	local menu = Theme.Menu
	local colour = props.Colour or menu.Colours[1]
	assert(table.find(menu.Colours, colour), `{colour} is not a menu colour (Theme.Menu.Colours)`)
	local band = (Theme.Plates :: any)[colour] :: Types.Plate

	local root = trove:Add(Scale.Mount(props.Name, Theme.Layer.Modal))
	local gui = root.Gui
	gui.Enabled = false
	-- The scrim reaches past the safe area (a ScreenGui never clips) to the screen edges, notch included; it
	-- swallows taps on the world behind.
	local scrim = Primitives.Fill(Theme.Colour.Scrim, menu.Scrim, "Shell")
	scrim.Name = "Scrim"
	scrim.Active = true
	scrim.Position = UDim2.fromScale(-1, -1)
	scrim.Size = UDim2.fromScale(3, 3)
	scrim.Parent = root.Frame

	local panel = Primitives.Frame("Shell")
	panel.Name = "Panel"
	panel.Parent = root.Frame
	local pop = Primitives.Scale(panel, "OpenScale")
	local plate = Primitives.Plate("Shell", nil, menu.Radius, menu.Line, menu.Drop)
	plate.Surface.Size = UDim2.fromScale(1, 1)
	plate.Surface.ZIndex = Theme.ZIndex.Base
	Primitives.Paint(plate, Theme.Plates.Panel, false, false)
	plate.Surface.Parent = panel

	-- Everything sits on the face: inside the outline and above the drop edge.
	local inner = Primitives.Frame("Shell")
	inner.Name = "Inner"
	inner.Size = UDim2.fromScale(1, 1)
	inner.ZIndex = Theme.ZIndex.Content
	inner.Parent = panel
	Primitives.Pad(inner, menu.Line, menu.Line, menu.Line + menu.Drop, menu.Line)

	-- Title band: a keycap strip inside the panel's top edge.
	local bandFrame = Primitives.Frame("Shell")
	bandFrame.Name = "Band"
	bandFrame.Size = UDim2.new(1, 0, 0, menu.Band)
	bandFrame.ZIndex = Theme.ZIndex.Content
	bandFrame.Parent = inner
	local bandPlate = Primitives.Plate("Shell", nil, menu.Radius - menu.Line, menu.Line)
	bandPlate.Surface.Size = UDim2.fromScale(1, 1)
	Primitives.Paint(bandPlate, band, false, true)
	bandPlate.Surface.Parent = bandFrame
	local icon = Primitives.Icon(props.Icon or "Star", menu.Icon, "Shell")
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, menu.BandSide, 0.5, 0)
	icon.Visible = props.Icon ~= nil
	icon.ZIndex = Theme.ZIndex.Content
	icon.Parent = bandFrame
	local title = Primitives.Label("Title", band, "Shell")
	title.Name = "Title"
	local titleLeft = menu.BandSide + (if props.Icon then menu.Icon + Theme.Space.S else 0)
	title.Position = UDim2.fromOffset(titleLeft, 0)
	title.Size = UDim2.new(1, -titleLeft - Theme.Size.Tap - menu.BandSide, 1, 0)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = Theme.ZIndex.Content
	title.Text = props.Title
	title.Parent = bandFrame
	local close = trove:Add(Button.new({ Name = "Close", Size = "Close", OnClick = props.OnClose }))
	close.Instance.AnchorPoint = Vector2.new(1, 0.5)
	close.Instance.Position = UDim2.new(1, -Theme.Space.XS, 0.5, 0)
	close.Instance.ZIndex = Theme.ZIndex.Overlay
	close.Instance.Parent = bandFrame

	local body = Primitives.Scroll("Shell")
	body.Name = "Body"
	body.ZIndex = Theme.ZIndex.Content
	body.Parent = inner
	Primitives.Pad(body, menu.Pad, menu.Pad, menu.Pad, menu.Pad)
	Primitives.List(body, true, menu.Gap)

	local strip = Primitives.Frame("Shell")
	strip.Name = "Tabs"
	strip.Position = UDim2.new(0, menu.Pad, 0, menu.Band + menu.Gap)
	strip.Size = UDim2.new(1, -menu.Pad - menu.Pad, 0, Theme.Size.Tap)
	strip.ZIndex = Theme.ZIndex.Content
	strip.Parent = inner
	Primitives.List(strip, false, Theme.Space.XS)

	root:OnFit(function(fit: Types.Fit)
		local at, size = Layout.Panel(fit)
		panel.Position = UDim2.fromOffset(at.X, at.Y)
		panel.Size = UDim2.fromOffset(size.X, size.Y)
	end)

	local rows: { [string]: Types.Row } = {}
	local tabs: { [string]: Types.Button } = {}
	local shown: string? = nil

	local function renderTabs(content: Types.ShellContent)
		local list: { Types.Tab } = if content.Tabs then content.Tabs else {}
		local visible = #list > 1
		local top = menu.Band + (if visible then menu.Gap + Theme.Size.Tap else 0)
		strip.Visible = visible
		body.Position = UDim2.fromOffset(0, top)
		body.Size = UDim2.new(1, 0, 1, -top)
		if not visible then
			return
		end
		-- A selected tab wears the menu's colour; the plate names are the variant names but for Green.
		local selected = (if colour == "Green" then "Primary" else colour) :: Types.Variant
		-- Equal shares of the strip, less the gaps between them.
		local gaps = Theme.Space.XS * (#list - 1) / #list
		for order, tab in list do
			local tabProps: Types.ButtonProps = {
				Name = `Tab_{tab.Name}`,
				Text = tab.Name,
				Badge = tab.Badge,
				Variant = (if tab.Name == content.Tab then selected else "Secondary") :: Types.Variant,
				LayoutOrder = order,
				OnClick = function()
					if content.OnTab then
						content.OnTab(tab.Name)
					end
				end,
			}
			local button = tabs[tab.Name] or Button.new(tabProps)
			tabs[tab.Name] = button
			button.Instance.Parent = strip
			button:Update(tabProps)
			button.Instance.Size = UDim2.new(1 / #list, -gaps, 0, Theme.Size.Tap)
		end
	end

	local shell = {} :: Types.Shell
	shell.Gui = gui
	function shell.Render(_self: Types.Shell, content: Types.ShellContent)
		renderTabs(content)
		local kept: { [string]: true } = {}
		for order, rowProps in content.Rows do
			local name = rowProps.Name
			assert(not kept[name], `two rows named {name} in the {props.Name} menu`)
			kept[name] = true
			local placed = table.clone(rowProps)
			placed.LayoutOrder = order
			local row = rows[name]
			if row then
				row:Update(placed)
			else
				local made = Row.new(placed)
				made.Instance.Parent = body
				rows[name] = made
			end
		end
		for name, row in rows do
			if not kept[name] then
				rows[name] = nil
				row:Destroy()
			end
		end
		if content.Tab ~= shown then
			shown = content.Tab
			body.CanvasPosition = Vector2.zero
		end
	end
	function shell.Open(_self: Types.Shell)
		gui.Enabled = true
		Motion.Pop(pop)
	end
	function shell.Close(_self: Types.Shell)
		gui.Enabled = false
	end
	function shell.Destroy(_self: Types.Shell)
		for _, row in rows do
			row:Destroy()
		end
		for _, tab in tabs do
			tab:Destroy()
		end
		trove:Destroy()
	end
	return shell
end

return Shell
