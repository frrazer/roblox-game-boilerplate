--!strict

-- Owns everything on screen: the always-visible layers (Screens/*, then each feature's Screen) and one menu per
-- Config/Menus entry that a feature page attaches to. Pages are plain functions of the current state, so this is the
-- one place that redraws: soon after any change of the player's data or attributes, and every second for countdowns.
local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local FeatureLoader = require(ReplicatedStorage.FeatureLoader)
local Locale = require(ReplicatedStorage.Utils.Locale)
local Menus = require(ReplicatedStorage.Config.Menus)
local Packets = require(ReplicatedStorage.Packets)
local Signal = require(ReplicatedStorage.Packages.Signal)
local Trove = require(ReplicatedStorage.Packages.Trove)
local UI = require(script.Parent.Parent.UI)
local Menu = require(script.Menu)
local Types = require(script.Types)

local NO_ANSWER = "No answer, try again."

local UIController = {
	Name = "UIController",
	Dependencies = { "DataController", "SoundController" },
	-- Fired with true when a menu opens, false when it closes.
	ModalChanged = Signal.new() :: Signal.Signal<boolean>,
	-- Fired with the text of each toast; the Notifications screen displays them.
	Notified = Signal.new() :: Signal.Signal<string, UI.NoticeKind?>,
}
local registry: { [string]: any } = {}
local menus: { Types.Menu } = {}
local screens: { Types.Screen } = {}
local current: Types.Menu? = nil
local trove = Trove.new()
local busy = false
local autoOpened = false
local pending: thread? = nil

local function speak(text: string): string
	return Locale.Upper(Locale.Text(text))
end

local function find(name: string): Types.Menu?
	for _, menu in menus do
		if menu.Name == name then
			return menu
		end
	end
	return nil
end

local function refresh()
	pending = nil
	for _, screen in screens do
		if screen.Refresh then
			screen.Refresh()
		end
	end
	if not autoOpened and registry.DataController:IsLoaded() then
		autoOpened = true
		for _, menu in menus do
			local tab = menu.AutoOpen()
			if tab then
				UIController:Open(menu.Name, tab)
				break
			end
		end
	end
	if current then
		current.Refresh()
	end
end

-- Many changes in one frame redraw once.
local function schedule()
	if not pending then
		pending = task.defer(refresh)
	end
end

-- A menu takes the whole screen: Roblox's touch controls, chat and player list, drawn over everything, step aside.
local hidden: { Enum.CoreGuiType } = {}
local function setAside(aside: boolean)
	GuiService.TouchControlsEnabled = not aside
	for _, kind in hidden do
		StarterGui:SetCoreGuiEnabled(kind, true)
	end
	table.clear(hidden)
	if aside then
		for _, kind in { Enum.CoreGuiType.Chat, Enum.CoreGuiType.PlayerList } do
			-- Only what the game shows, so closing brings back exactly that.
			if StarterGui:GetCoreGuiEnabled(kind) then
				table.insert(hidden, kind)
				StarterGui:SetCoreGuiEnabled(kind, false)
			end
		end
	end
end

-- Opens a menu, on a tab if given, and closes the one that was open. Unknown names do nothing: the feature that
-- fills the menu may have been removed.
function UIController.Open(_self: any, name: string, tab: string?)
	local menu = find(name)
	if not menu then
		return
	end
	if menu == current then
		if tab then
			menu.Open(tab)
		end
		return
	end
	if current then
		UIController:Close(current.Name)
	end
	current = menu
	Packets.ScreenOpened:Fire(name)
	registry.SoundController:PlaySfx("Open")
	menu.Open(tab)
	setAside(true)
	UIController.ModalChanged:Fire(true)
end

function UIController.Close(_self: any, name: string)
	local menu = current
	if not menu or menu.Name ~= name then
		return
	end
	current = nil
	menu.Close()
	setAside(false)
	UIController.ModalChanged:Fire(false)
end

function UIController.Notify(_self: any, text: string, kind: UI.NoticeKind?)
	UIController.Notified:Fire(text, kind)
end

function UIController.IsModalOpen(_self: any): boolean
	return current ~= nil
end

function UIController.IsOpen(_self: any, name: string): boolean
	return current ~= nil and current.Name == name
end

local function click()
	registry.SoundController:PlaySfx("Click")
end

local function request(fire: () -> (boolean?, any), reply: Types.Reply?)
	if busy then
		return
	end
	busy = true
	click()
	task.spawn(function()
		local called, ok, value = pcall(fire)
		busy = false
		if not called or ok == nil then
			if not called then
				warn(`[UIController] Request failed: {ok}`)
			end
			registry.SoundController:PlaySfx("Error")
			UIController:Notify(NO_ANSWER, "Bad")
			return
		end
		local text: string?, sound: string? = nil, nil
		if reply then
			text, sound = reply(ok, value)
		end
		if text then
			UIController:Notify(text, if not ok then "Bad" elseif sound == "Reward" then "Reward" else "Good")
		end
		if sound or not ok then
			registry.SoundController:PlaySfx(sound or "Error")
		end
		schedule()
	end)
end

function UIController.Init(_self: any, controllers: { [string]: any })
	registry = controllers
end

function UIController.Start(_self: any)
	UI.Speak(speak)
	Locale.OnReady(function()
		UI.Speak(speak)
	end)
	local root = script.Parent.Parent
	local data = registry.DataController
	local context: Types.Context = {
		Controllers = registry,
		Data = function(path: { string | number }): any
			return data:Get(path)
		end,
		Notify = function(text: string, kind: UI.NoticeKind?)
			UIController:Notify(text, kind)
		end,
		Open = function(name: string, tab: string?)
			UIController:Open(name, tab)
		end,
		Close = function(name: string)
			UIController:Close(name)
		end,
		Click = click,
		Request = request,
		Menus = function(): { Types.Menu }
			return menus
		end,
	}

	local pages: { [string]: { Types.Page } } = {}
	for _, spec in Menus do
		pages[spec.Name] = {}
	end
	for _, new in FeatureLoader.Load(root, "^Page$") do
		local made: any = new(context)
		for _, page: Types.Page in if made.Name then { made } else made do
			assert(pages[page.Menu], `page {page.Name}: no menu named {page.Menu} in Config/Menus`)
			table.insert(pages[page.Menu], page)
		end
	end
	for _, spec in Menus do
		if #pages[spec.Name] > 0 then
			table.insert(menus, Menu.new(context, spec, pages[spec.Name]))
		end
	end

	for _, new in { require(script.Screens.Hud) :: any, require(script.Screens.Notifications) } do
		table.insert(screens, new(context))
	end
	for _, new in FeatureLoader.Load(root, "^Screen$") do
		table.insert(screens, new(context))
	end
	Packets.ScreenOpened:Fire("Hud")
	-- Every icon ahead of the first menu that shows it.
	trove:Add(task.spawn(function()
		local icons: { any } = {}
		for _, id in UI.Theme.Icon :: any do
			table.insert(icons, id)
		end
		for _, art in UI.Theme.Art :: any do
			table.insert(icons, art.Image)
		end
		ContentProvider:PreloadAsync(icons)
	end))

	trove:Add(Packets.Notify.OnClientEvent:Connect(function(text: string, kind: string)
		UIController:Notify(text, kind :: any)
	end) :: any)
	trove:Add(data:Observe({}, schedule))
	trove:Connect(Players.LocalPlayer.AttributeChanged, schedule)
	trove:Add(task.spawn(function()
		while true do
			schedule()
			task.wait(1)
		end
	end))
end

function UIController.Destroy(_self: any)
	trove:Clean()
	if pending then
		task.cancel(pending)
		pending = nil
	end
	if current then
		setAside(false)
	end
	for _, screen in screens do
		screen.Destroy()
	end
	for _, menu in menus do
		menu.Destroy()
	end
	table.clear(screens)
	table.clear(menus)
	current = nil
end

return UIController
