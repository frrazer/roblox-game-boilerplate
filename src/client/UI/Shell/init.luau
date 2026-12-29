--!strict

-- THE menu window: a modal screen is data only. It takes the whole screen (Layout.Window) and never scrolls: a header
-- with the title, the wallet and the close key; a rail of tabs on the left from two tabs up; then either cards (select
-- one, act with the footer's main key) or rows; and a footer that speaks of the selected card, or gives the page's Status.
-- What does not fit a page goes to the next one, with two big keys in the footer. Render(content) shows a whole new state:
-- cards and rows are matched by Name, so the ones that stay keep their instance (and the text being typed in them).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Button = require(script.Parent.Components.Button)
local Card = require(script.Parent.Components.Card)
local Display = require(script.Parent.Components.Display)
local Layout = require(script.Parent.Layout)
local Motion = require(script.Parent.Motion)
local Primitives = require(script.Parent.Primitives)
local Row = require(script.Parent.Components.Row)
local Scale = require(script.Parent.Scale)
local Theme = require(script.Parent.Theme)
local Types = require(script.Parent.Types)

type Item = { Instance: GuiObject, Update: (self: any, props: any) -> (), Destroy: (self: any) -> () }

local Shell = {}

local function place(object: GuiObject, rect: Layout.Rect)
	object.Position = UDim2.fromOffset(rect.At.X, rect.At.Y)
	object.Size = UDim2.fromOffset(rect.Size.X, rect.Size.Y)
end

function Shell.new(props: Types.ShellProps): Types.Shell
	local trove = Trove.new()
	local menu, s, space = Theme.Menu, Theme.Size, Theme.Space

	local root = trove:Add(Scale.Mount(props.Name, Theme.Layer.Modal))
	local gui = root.Gui
	gui.Enabled = false
	-- The room reaches past the safe area to the screen's edges, notch included, and swallows taps on the world behind.
	local back = Primitives.Fill(Theme.Colour.Room, 0, "Shell")
	back.Name = "Back"
	back.Active = true
	back.Position = UDim2.fromScale(-0.5, -0.5)
	back.Size = UDim2.fromScale(2, 2)
	back.Parent = root.Frame
	local room = Primitives.Art(Theme.Art.Room, "Shell")
	room.Name = "Room"
	room.AnchorPoint = Vector2.new(0.5, 0.5)
	room.Position = UDim2.fromScale(0.5, 0.5)
	room.Size = UDim2.fromScale(1.25, 1.15)
	room.Parent = root.Frame
	-- The bars behind the header and the footer, to the screen's edges.
	local head = Primitives.Fill(Theme.Colour.Ink, 0, "Shell")
	head.Name = "Head"
	head.Position = UDim2.new(-0.5, 0, 0, -menu.Band)
	head.Size = UDim2.new(2, 0, 0, menu.Band + menu.Strip)
	head.Parent = root.Frame
	local base = Primitives.Fill(Theme.Colour.Foot, 0, "Shell")
	base.Name = "Base"
	base.Parent = root.Frame

	local panel = Primitives.Frame("Shell")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(1, 1)
	panel.Parent = root.Frame
	local pop = Primitives.Scale(panel, "OpenScale")
	local function zone(name: string): Frame
		local frame = Primitives.Frame("Shell")
		frame.Name = name
		frame.Parent = panel
		return frame
	end

	local band = zone("Band")
	local close = trove:Add(Button.new({ Name = "Close", Size = "Close", OnClick = props.OnClose }))
	close.Instance.AnchorPoint = Vector2.new(1, 0.5)
	close.Instance.Position = UDim2.fromScale(1, 0.5)
	close.Instance.Parent = band
	local wallet = trove:Add(Display.new({ Name = "Balance", Icon = "Coin", Text = "" }))
	wallet.Instance.AnchorPoint = Vector2.new(1, 0)
	wallet.Instance.Position = UDim2.new(1, -s.Tap - space.M - space.M, 0, 0)
	wallet.Instance.Parent = band
	local title = Primitives.Label("Title", Theme.Plates.Card, "Shell")
	title.Name = "Title"
	title.Position = UDim2.fromOffset(space.S, 0)
	title.Size = UDim2.new(1, -space.S - s.Tap - space.M - space.M - s.DisplayWidth - space.M, 1, -space.XS)
	title.TextXAlignment = Enum.TextXAlignment.Left
	Primitives.Say(title, props.Title)
	title.Parent = band

	local rail = zone("Tabs")
	Primitives.List(rail, true, menu.Gap).VerticalAlignment = Enum.VerticalAlignment.Center
	local body = zone("Body")
	local empty = Primitives.Label("Body", Theme.Plates.Card, "Shell")
	empty.Name = "Empty"
	empty.AnchorPoint = Vector2.new(0.5, 0.5)
	empty.Position = UDim2.fromScale(0.5, 0.5)
	empty.Size = UDim2.new(1, 0, 0, s.Tap)
	empty.TextXAlignment = Enum.TextXAlignment.Center
	empty.Parent = body

	local foot = zone("Foot")
	local pager = Primitives.Frame("Shell")
	pager.Name = "Pager"
	pager.Size = UDim2.new(0, s.Tap + menu.Pager + s.Tap, 1, 0)
	pager.Parent = foot
	local count = Primitives.Label("Body", Theme.Plates.Card, "Shell")
	count.Name = "Count"
	count.TextXAlignment = Enum.TextXAlignment.Center
	count.Size = UDim2.fromScale(1, 1)
	count.Parent = pager
	local about = Primitives.Label("Body", Theme.Plates.Card, "Shell")
	about.Name = "About"
	local note = Primitives.Label("Small", Theme.Plates.Card, "Shell")
	note.Name = "Note"
	note.TextColor3 = Theme.Colour.Mist
	local aboutIcon = Primitives.Icon("Star", s.ButtonIcon, "Shell")
	aboutIcon.Name = "AboutIcon"
	aboutIcon.AnchorPoint = Vector2.new(0, 0.5)
	aboutIcon.Parent = foot
	for _, label in { about, note } do
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Parent = foot
	end

	local cards: { [string]: Item } = {}
	local rows: { [string]: Item } = {}
	local tabs: { [string]: Types.Button } = {}
	local act: Types.Button? = nil
	local content: Types.ShellContent? = nil
	-- What the player selected and the page they turned to, per tab.
	local selected: { [string]: string } = {}
	local pages: { [string]: number } = {}

	local render: () -> ()
	local function tapped()
		if content and content.OnTap then
			content.OnTap()
		end
		render()
	end
	local previous, following
	local function turn(by: number)
		local tab = content and content.Tab or ""
		pages[tab] = pages[tab] + by
		tapped()
	end
	previous = trove:Add(Button.new({
		Name = "Previous",
		Size = "S",
		OnClick = function()
			turn(-1)
		end,
	}))
	previous.Instance.Parent = pager
	following = trove:Add(Button.new({
		Name = "Next",
		Size = "S",
		OnClick = function()
			turn(1)
		end,
	}))
	following.Instance.AnchorPoint = Vector2.new(1, 0)
	following.Instance.Position = UDim2.fromScale(1, 0)
	following.Instance.Parent = pager

	-- Shows `list` from item `first`, `most` of them, each where `at` says; drops every other one.
	local function sync(
		items: { [string]: Item },
		list: { any },
		first: number,
		most: number,
		new: (any) -> Item,
		at: (index: number) -> Layout.Rect
	)
		local kept: { [string]: true } = {}
		for index, given in list do
			assert(not kept[given.Name], `two items named {given.Name} in the {props.Name} menu`)
			if index < first or index >= first + most then
				continue
			end
			kept[given.Name] = true
			local item = items[given.Name] or new(given)
			if items[given.Name] then
				item:Update(given)
			else
				items[given.Name] = item
				item.Instance.Parent = body
			end
			item.Instance.LayoutOrder = index
			place(item.Instance, at(index - first))
		end
		for name, item in items do
			if not kept[name] then
				items[name] = nil
				item:Destroy()
			end
		end
	end

	local function renderTabs(shown: Types.ShellContent, list: { Types.Tab }, height: number)
		rail.Visible = #list > 1
		if #list < 2 then
			return
		end
		local tall = math.clamp((height + menu.Gap) // #list - menu.Gap, s.Tap, menu.Tab)
		for order, tab in list do
			local tabProps: Types.ButtonProps = {
				Name = `Tab_{tab.Name}`,
				Size = "Tab",
				Text = tab.Name,
				Icon = tab.Icon,
				Badge = tab.Badge,
				Variant = if tab.Name == shown.Tab then "Selected" else "Plain",
				LayoutOrder = order,
				OnClick = function()
					if shown.OnTab then
						shown.OnTab(tab.Name)
					end
				end,
			}
			local button = tabs[tab.Name] or Button.new(tabProps)
			if tabs[tab.Name] then
				button:Update(tabProps)
			else
				button.Instance.Parent = rail
				tabs[tab.Name] = button
			end
			button.Instance.Size = UDim2.new(1, 0, 0, tall)
		end
	end

	-- The page to show out of `total` items, `most` per page: the one the player turned to, else the one with `wanted`.
	local function page(tab: string, total: number, most: number, wanted: number): number
		local last = math.max(1, math.ceil(total / most))
		local now = math.clamp(pages[tab] or math.ceil(wanted / most), 1, last)
		pages[tab] = now
		pager.Visible = last > 1
		Primitives.Say(count, `{now} / {last}`)
		previous:Update({
			Text = "<",
			Variant = "Plain",
			Enabled = now > 1,
			OnClick = function()
				turn(-1)
			end,
		})
		following:Update({
			Text = ">",
			Variant = "Plain",
			Enabled = now < last,
			OnClick = function()
				turn(1)
			end,
		})
		return now
	end

	-- What the footer says, and its main key.
	local function renderFoot(status: Types.Status?, action: Types.ButtonProps?)
		if action then
			local actionProps = table.clone(action)
			actionProps.Size = "L"
			if act then
				act:Update(actionProps)
			else
				local made = Button.new(actionProps)
				made.Instance.AnchorPoint = Vector2.new(1, 0)
				made.Instance.Position = UDim2.fromScale(1, 0)
				made.Instance.Parent = foot
				act = made
			end
		elseif act then
			act:Destroy()
			act = nil
		end
		about.Visible = status ~= nil
		note.Visible = status ~= nil and status.Note ~= nil
		aboutIcon.Visible = status ~= nil and status.Icon ~= nil
		if not status then
			return
		end
		Primitives.Say(about, status.Text)
		Primitives.Say(note, status.Note or "")
		local left = if pager.Visible then pager.Size.X.Offset + space.S else 0
		if status.Icon then
			aboutIcon.Image = Primitives.IconId(status.Icon)
			aboutIcon.Position = UDim2.new(0, left, 0.5, 0)
			left += s.ButtonIcon + space.S
		end
		local right = if action then Button.Extent("L").X + space.M else 0
		local width = UDim.new(1, -left - right)
		-- Alone, the line may take two.
		local alone = status.Note == nil
		local top = -(Theme.Text.Body + Theme.Text.Small + space.XS) / 2
		about.TextWrapped = alone
		about.Position = if alone then UDim2.fromOffset(left, 0) else UDim2.new(0, left, 0.5, top)
		about.Size = UDim2.new(1, -left - right, if alone then 1 else 0, if alone then 0 else Theme.Text.Body)
		note.Position = UDim2.new(0, left, 0.5, top + Theme.Text.Body + space.XS)
		note.Size = UDim2.new(width, UDim.new(0, Theme.Text.Small))
	end

	local function select(name: string)
		selected[content and content.Tab or ""] = name
		tapped()
	end

	local function renderCards(tab: string, list: { Types.CardProps }, area: Vector2)
		local shown = content :: Types.ShellContent
		local hero = nil
		for index, card in list do
			hero = if card.Hero then index else hero
		end
		local most, rects = Layout.Cards(area, #list, shown.Size, hero)
		-- The player's card, else the one the page puts forward, else the first.
		local wanted = 1
		for index, card in list do
			if card.Name == selected[tab] then
				wanted = index
				break
			elseif card.Selected and wanted == 1 then
				wanted = index
			end
		end
		local first = (page(tab, #list, most, wanted) - 1) * most + 1
		if wanted < first or wanted >= first + most then
			wanted = first -- the footer always speaks of a card on screen
		end
		-- One name too long for its card: every name of the page may take two lines.
		local wrap = false
		for index, card in list do
			local rect = rects[index - first + 1]
			if rect and index ~= hero then
				local text = Theme.Text[if rect.Size.Y >= s.Big then "Key" else "Small" :: Types.TextRole]
				wrap = wrap or Primitives.Wide(card.Title or "", text) + space.M > rect.Size.X
			end
		end
		local marked = table.clone(list)
		for index, card in list do
			local copy = table.clone(card)
			copy.Selected = index == wanted
			local rect = rects[index - first + 1]
			copy.Wrap = wrap
			copy.Height = if rect then rect.Size.Y else nil
			copy.Width = if rect then rect.Size.X else nil
			marked[index] = copy
		end
		sync(cards, marked, first, most, function(card)
			return Card.new(card, select) :: any
		end, function(index)
			return rects[index + 1]
		end)
		local card = list[wanted]
		renderFoot(
			if card
				then {
					Text = card.About or card.Note or card.Title or "",
					Note = if card.About then card.Note else nil,
				}
				else nil,
			card and card.Action
		)
	end

	function render()
		local shown = content
		if not shown then
			return
		end
		local tabList: { Types.Tab } = shown.Tabs or {}
		local tab = shown.Tab or ""
		local list = shown.Cards
		local rowList: { Types.RowProps } = shown.Rows or {}
		local window = Layout.Window(root.Fit, #tabList > 1)
		place(band, window.Band)
		place(rail, window.Rail)
		place(body, window.Body)
		place(foot, window.Foot)
		local under = window.Foot.At.Y - menu.Gap / 2
		base.Position = UDim2.new(-0.5, 0, 0, under)
		base.Size = UDim2.new(2, 0, 1, -under + menu.Band)
		wallet.Instance.Visible = shown.Wallet ~= nil
		wallet:SetText(shown.Wallet or "")
		renderTabs(shown, tabList, window.Rail.Size.Y)
		empty.Visible = #(list or rowList :: { any }) == 0
		Primitives.Say(empty, shown.Empty or "")

		if list then
			sync(rows, {}, 1, 0, Row.new :: any, function(): any
				return nil
			end)
			renderCards(tab, list, window.Body.Size)
		else
			sync(cards, {}, 1, 0, Card.new :: any, function(): any
				return nil
			end)
			local fits, height = Layout.Stack(window.Body.Size.Y, #rowList, shown.Dense)
			local first = (page(tab, #rowList, fits, 1) - 1) * fits + 1
			local step = height + menu.Gap
			-- A short page stands in the middle, a list starts at the top.
			local top = if shown.Dense
				then 0
				else (window.Body.Size.Y - math.min(fits, #rowList) * step + menu.Gap) // 2
			local sized = table.clone(rowList)
			for index, row in rowList do
				local copy = table.clone(row)
				copy.Height = height
				sized[index] = copy
			end
			sync(rows, sized, first, fits, Row.new :: any, function(index)
				return {
					At = Vector2.new(0, top + index * step),
					Size = Vector2.new(window.Body.Size.X, height),
				}
			end)
			renderFoot(shown.Status, nil)
		end
	end
	root:OnFit(render)

	local shell = {} :: Types.Shell
	shell.Gui = gui
	function shell.Render(_self: Types.Shell, next: Types.ShellContent)
		content = next
		render()
	end
	-- Opens afresh: on the card and the page the content puts forward.
	function shell.Open(_self: Types.Shell)
		table.clear(selected)
		table.clear(pages)
		render()
		gui.Enabled = true
		Motion.Pop(pop)
	end
	function shell.Close(_self: Types.Shell)
		gui.Enabled = false
	end
	function shell.Destroy(_self: Types.Shell)
		for _, items in { cards, rows, tabs :: any } do
			for _, item in items do
				item:Destroy()
			end
		end
		if act then
			act:Destroy()
		end
		trove:Destroy()
	end
	return shell
end

return Shell
