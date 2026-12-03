--!strict

-- The first-minute tutorial (docs/features/tutorial.md) on the kit's Guide: the current step's card low on the
-- screen and a gold arrow at the key to tap (a Hud key, or the Equip key once Items is open), plus a gold beam
-- from the character to the nearest coin on the coin step. The server decides the step (TutorialService, the
-- TutorialStep player attribute); this screen only shows it. The card steps aside while a menu or a toast is up.
-- assets/ui/Tutorial.model.json is an empty ScreenGui; the kit draws everything inside the safe area.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Tutorial = require(ReplicatedStorage.Config.Tutorial)
local UI = require(script.Parent.Parent.Parent.Parent:WaitForChild("UI"))
local Types = require(script.Parent.Parent.Types)

local ATTRIBUTE = "TutorialStep"
local REFRESH = 0.2 -- seconds between target lookups (menus open, rows redraw, keys move)
local TOAST_SECONDS = 3 -- how long a notification keeps the card away (Screens/Notifications.luau)
local COIN_STEP = "FirstCoin"

local Screen = {}

local function nearestCoin(from: Vector3): BasePart?
	local best: BasePart? = nil
	local bestDistance = math.huge
	for _, coin in CollectionService:GetTagged("Coin") do
		if coin:IsA("BasePart") and coin.Transparency < 1 and coin:IsDescendantOf(workspace) then
			local distance = (coin.Position - from).Magnitude
			if distance < bestDistance then
				best, bestDistance = coin, distance
			end
		end
	end
	return best
end

-- True when the GuiObject and every GuiObject ancestor are visible, in an enabled ScreenGui.
local function shown(object: Instance): boolean
	local current: Instance? = object
	while current do
		if current:IsA("GuiObject") and not current.Visible then
			return false
		elseif current:IsA("ScreenGui") then
			return current.Enabled
		end
		current = current.Parent
	end
	return false
end

function Screen.new(context: Types.Context, gui: ScreenGui): Types.Screen
	local trove = Trove.new()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local root = trove:Add(UI.Mount(gui, UI.Theme.Layer.Toast))
	local guide = trove:Add(UI.Guide.new({ Root = root }))
	local beam = trove:Extend()
	local beaming = false
	local toastUntil = 0

	local function current(): Tutorial.Step?
		local id = player:GetAttribute(ATTRIBUTE)
		for _, step in Tutorial.Steps do
			if step.Id == id then
				return step
			end
		end
		return nil
	end

	-- A menu is open: any enabled screen on the Modal layer.
	local function menuOpen(): boolean
		for _, screen in playerGui:GetChildren() do
			if screen:IsA("ScreenGui") and screen.Enabled and screen.DisplayOrder == UI.Theme.Layer.Modal then
				return true
			end
		end
		return false
	end

	-- The Hud's key named `name`, and everything else the Hud shows (its other keys, the coin counter).
	local function hudKeys(name: string): (GuiObject?, { GuiObject })
		local hud = playerGui:FindFirstChild("Hud")
		local layer = hud and hud:FindFirstChild("KitRoot")
		local found: GuiObject? = nil
		local others: { GuiObject } = {}
		for _, object in if layer then layer:GetChildren() else {} do
			if object:IsA("GuiObject") and shown(object) then
				if object.Name == name then
					found = object
				else
					table.insert(others, object)
				end
			end
		end
		return found, others
	end

	-- The key the arrow points at for this step now (nil: no arrow), and the keys it must stay clear of.
	local function target(step: Tutorial.Step): (GuiObject?, { GuiObject })
		local inside = step.Inside
		local screen = inside and playerGui:FindFirstChild(inside.Screen)
		if inside and screen and screen:IsA("ScreenGui") and screen.Enabled then
			for _, object in screen:GetDescendants() do
				if object:IsA("GuiButton") and object.Name == inside.Key and shown(object) then
					local label = object:FindFirstChild("Label", true)
					if label and label:IsA("TextLabel") and label.Text == inside.Text then
						return object, {}
					end
				end
			end
			return nil, {}
		end
		if not step.Target or menuOpen() then
			return nil, {}
		end
		return hudKeys(step.Target)
	end

	local function beamToCoins()
		local attachment0 = beam:Add(Instance.new("Attachment"))
		local attachment1 = beam:Add(Instance.new("Attachment"))
		local line = beam:Add(Instance.new("Beam"))
		line.Name = "TutorialBeam"
		line.Attachment0 = attachment0
		line.Attachment1 = attachment1
		line.Width0, line.Width1 = 0.6, 0.6
		line.FaceCamera = true
		line.Color = ColorSequence.new(Color3.fromRGB(255, 214, 64))
		line.Transparency = NumberSequence.new(0.2)
		line.LightEmission = 0.6
		return function()
			local rootPart = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local coin = if rootPart and rootPart:IsA("BasePart") then nearestCoin(rootPart.Position) else nil
			if rootPart and coin then
				attachment0.Parent = rootPart
				attachment1.Parent = coin
				line.Parent = rootPart
			else
				line.Parent = nil
			end
		end
	end
	local aimBeam: (() -> ())? = nil

	local function refresh()
		local step = current()
		local hidden = step == nil or menuOpen() or os.clock() < toastUntil
		if step and not hidden then
			local hint = if UserInputService.TouchEnabled and step.TouchText
				then step.TouchText
				else step.Text
			guide:Show({ Icon = step.Icon, Title = step.Title, Text = hint })
		else
			guide:Show(nil)
		end
		if step then
			guide:Point(target(step))
		else
			guide:Point(nil)
		end
		local wantBeam = step ~= nil and step.Id == COIN_STEP
		if wantBeam ~= beaming then
			beaming = wantBeam
			beam:Clean()
			aimBeam = if wantBeam then beamToCoins() else nil
		end
		if aimBeam then
			aimBeam()
		end
	end

	trove:Connect(context.Controllers.UIController.Notified, function()
		toastUntil = os.clock() + TOAST_SECONDS
		refresh()
	end)
	trove:Connect(player:GetAttributeChangedSignal(ATTRIBUTE), refresh)
	local elapsed = 0
	trove:Connect(RunService.Heartbeat, function(dt: number)
		elapsed += dt
		if elapsed >= REFRESH then
			elapsed = 0
			refresh()
		end
	end)
	refresh()

	return {
		Modal = false,
		StartsOpen = true,
		Open = function(_self: Types.Screen)
			gui.Enabled = true
		end,
		Close = function(_self: Types.Screen)
			gui.Enabled = false
		end,
		Destroy = function(_self: Types.Screen)
			trove:Destroy()
		end,
	}
end

return Screen
