--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packets = require(ReplicatedStorage.Packets)
local Signal = require(ReplicatedStorage.Packages.Signal)
local Trove = require(ReplicatedStorage.Packages.Trove)
local WaitFor = require(ReplicatedStorage.Packages.WaitFor)
local DeviceScale = require(script.DeviceScale)
local Types = require(script.Types)

local modules: { [string]: Types.ScreenModule } = {
	Hud = require(script.Screens.Hud),
	Shop = require(script.Screens.Shop),
	Notifications = require(script.Screens.Notifications),
	Leaderboard = require(script.Screens.Leaderboard),
	Settings = require(script.Screens.Settings),
	DailyReward = require(script.Screens.DailyReward),
	Quests = require(script.Screens.Quests),
	Inventory = require(script.Screens.Inventory),
	Rewards = require(script.Screens.Rewards),
	Tutorial = require(script.Screens.Tutorial),
}

local UIController = {
	Name = "UIController",
	Dependencies = { "DataController", "SoundController" },
	ModalChanged = Signal.new() :: Signal.Signal<boolean>,
	-- Fired with the text of each toast; the Notifications screen displays them.
	Notified = Signal.new() :: Signal.Signal<string>,
}
local notifyConnection: { Disconnect: (self: any) -> () }? = nil
local registry: { [string]: any } = {}
local screens: { [string]: Types.Screen } = {}
local opened: { [string]: boolean } = {}
local pending: { any } = {}
local destroyed = false
local trove = Trove.new()

function UIController.Init(_self: any, controllers: { [string]: any })
	registry = controllers
end

function UIController.Open(_self: any, name: string)
	local screen = screens[name]
	if not screen or opened[name] then
		return
	end
	if screen.Modal then
		for otherName in opened do
			if screens[otherName].Modal then
				UIController:Close(otherName)
			end
		end
	end
	opened[name] = true
	Packets.ScreenOpened:Fire(name)
	if screen.Modal then
		registry.SoundController:PlaySfx("Open")
	end
	screen:Open()
	if screen.Modal then
		UIController.ModalChanged:Fire(true)
	end
end

function UIController.Close(_self: any, name: string)
	local screen = screens[name]
	if not screen or not opened[name] then
		return
	end
	opened[name] = nil
	screen:Close()
	if screen.Modal then
		UIController.ModalChanged:Fire(false)
	end
end

function UIController.Notify(_self: any, text: string)
	UIController.Notified:Fire(text)
end

function UIController.IsModalOpen(_self: any): boolean
	for name in opened do
		if screens[name].Modal then
			return true
		end
	end
	return false
end

function UIController.IsOpen(_self: any, name: string): boolean
	return opened[name] == true
end

function UIController.Start(_self: any)
	local context: Types.Context = {
		Controllers = registry,
		Open = function(name: string)
			UIController:Open(name)
		end,
		Close = function(name: string)
			UIController:Close(name)
		end,
		Notify = function(text: string)
			UIController:Notify(text)
		end,
	}
	trove:Add(task.spawn(function()
		DeviceScale.Watch(trove, Players.LocalPlayer:WaitForChild("PlayerGui"))
	end))
	notifyConnection = Packets.Notify.OnClientEvent:Connect(function(text: string)
		UIController:Notify(text)
	end) :: any
	for name, module in modules do
		local promise = WaitFor.Child(Players.LocalPlayer, "PlayerGui", 15)
			:andThen(function(playerGui: Instance)
				return WaitFor.Child(playerGui, name, 15)
			end)
			:andThen(function(gui: Instance)
				if destroyed then
					return
				end
				if not gui:IsA("ScreenGui") then
					error(`{gui:GetFullName()} is a {gui.ClassName}, not a ScreenGui`)
				end
				gui.ResetOnSpawn = false
				local screen = module.new(context, gui)
				screens[name] = screen
				if screen.StartsOpen then
					UIController:Open(name)
				else
					screen:Close()
				end
			end)
			:catch(function(problem: any)
				warn(
					`[UIController] {name} screen disabled; needs a ScreenGui at PlayerGui.{name}: {tostring(
						problem
					)}`
				)
			end)
		table.insert(pending, promise)
	end
end

function UIController.Destroy(_self: any)
	destroyed = true
	trove:Clean()
	if notifyConnection then
		notifyConnection:Disconnect()
		notifyConnection = nil
	end
	for _, promise in pending do
		promise:cancel()
	end
	table.clear(pending)
	for _, screen in screens do
		screen:Destroy()
	end
	table.clear(screens)
	table.clear(opened)
end

return UIController
