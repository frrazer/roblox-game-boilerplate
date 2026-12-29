--!strict

-- One menu: a Config/Menus entry drawn by the kit Shell, filled with the pages features attach to it. This is the only
-- place a menu is built; a game reskins it in UI/Theme and changes its content in the pages.
local Menus = require(game:GetService("ReplicatedStorage").Config.Menus)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Types)

type Spec = Menus.Menu

local Menu = {}

local function badgeOf(pages: { Types.Page }): string?
	for _, page in pages do
		local badge = page.Badge and page.Badge()
		if badge then
			return badge
		end
	end
	return nil
end

function Menu.new(context: Types.Context, spec: Spec, pages: { Types.Page }): Types.Menu
	table.sort(pages, function(a, b)
		local first, second = a.Order or 0, b.Order or 0
		return if first == second then a.Name < b.Name else first < second
	end)
	-- Tab name -> its pages, and the tab names in page order.
	local tabs: { [string]: { Types.Page } } = {}
	local names: { string } = {}
	for _, page in pages do
		local tab = page.Tab or spec.Title
		if not tabs[tab] then
			tabs[tab] = {}
			table.insert(names, tab)
		end
		table.insert(tabs[tab], page)
	end
	local current = names[1]
	local open = false

	local shell = UI.Shell.new({
		Name = spec.Name,
		Title = spec.Title,
		Icon = spec.Icon,
		Colour = spec.Colour,
		OnClose = function()
			context.Click()
			context.Close(spec.Name)
		end,
	})

	local menu = {} :: Types.Menu
	menu.Name = spec.Name
	menu.Icon = spec.Icon
	menu.Key = spec.Key

	local function opened()
		for _, page in tabs[current] do
			if page.Opened then
				page.Opened()
			end
		end
	end

	function menu.Refresh()
		if not open then
			return
		end
		local strip: { UI.Tab } = {}
		for _, name in names do
			table.insert(strip, { Name = name, Badge = badgeOf(tabs[name]) })
		end
		local rows: { UI.RowProps } = {}
		for _, page in tabs[current] do
			for _, row in page.Render() do
				table.insert(rows, row)
			end
		end
		shell:Render({
			Rows = rows,
			Tabs = strip,
			Tab = current,
			OnTab = function(name: string)
				if name ~= current then
					context.Click()
					menu.Open(name)
				end
			end,
		})
	end
	function menu.Badge(): string?
		return badgeOf(pages)
	end
	function menu.AutoOpen(): string?
		for _, name in names do
			for _, page in tabs[name] do
				if page.AutoOpen and page.AutoOpen() then
					return name
				end
			end
		end
		return nil
	end
	-- Opens on `tab`, or on the tab it showed last; an open menu only changes tab.
	function menu.Open(tab: string?)
		if tab and tabs[tab] then
			current = tab
		end
		local wasOpen = open
		open = true
		opened()
		menu.Refresh()
		if not wasOpen then
			shell:Open()
		end
	end
	function menu.Close()
		open = false
		shell:Close()
	end
	function menu.Destroy()
		shell:Destroy()
	end
	return menu
end

return Menu
