--!strict

-- The first-minute tutorial (docs/features/tutorial.md) on the kit's Guide: the current step's card and a gold arrow at the key to tap (a Hud key, or the Equip key once Items is open), plus a gold beam
-- from the character to the nearest coin on the coin step. The server decides the step (TutorialService, the
-- TutorialStep player attribute); this screen only shows it. The card steps aside while a menu or a toast is up.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Trove = require(ReplicatedStorage.Packages.Trove)
local Tutorial = require(ReplicatedStorage.Features.Tutorial.Config)
local UI = require(script.Parent.Parent.Parent.UI)
local Types = require(script.Parent.Parent.Parent.Controllers.UIController.Types)

local ATTRIBUTE = "TutorialStep"
local REFRESH = 0.2 -- seconds between target lookups (menus open, rows redraw, keys move)
local COIN_STEP = "FirstCoin"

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

return function(context: Types.Context): Types.Screen
	local trove = Trove.new()
	local controller = context.Controllers.UIController
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local root = UI.Mount("Tutorial", UI.Theme.Layer.Toast)
	-- Added first, so it is destroyed before the screen it draws on.
	local guide = trove:Add(UI.Guide.new({ Root = root }))
	trove:Add(root)
	local beam = trove:Extend()
	local beamFrom: BasePart?, beamAt: BasePart? = nil, nil

	local function current(): Tutorial.Step?
		local id = player:GetAttribute(ATTRIBUTE)
		for _, step in Tutorial.Steps do
			if step.Id == id then
				return step
			end
		end
		return nil
	end

	-- A notification is on screen, in the card's place.
	local function notified(): boolean
		local screen = playerGui:FindFirstChild("Notifications")
		return screen ~= nil and screen:FindFirstChild("Toast", true) ~= nil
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
					if label and label:IsA("TextLabel") and label.Text == UI.Spoken(inside.Text) then
						return object, {}
					end
				end
			end
			return nil, {}
		end
		if not step.Target or controller:IsModalOpen() then
			return nil, {}
		end
		return hudKeys(step.Target)
	end

	-- Built on the character and the coin, and again when either changes: a respawn destroys what it held.
	local function beamTo(rootPart: BasePart, coin: BasePart)
		local attachment0 = beam:Add(Instance.new("Attachment"))
		local attachment1 = beam:Add(Instance.new("Attachment"))
		local line = beam:Add(Instance.new("Beam"))
		line.Name = "TutorialBeam"
		line.Attachment0 = attachment0
		line.Attachment1 = attachment1
		line.Width0, line.Width1 = 0.6, 0.6
		line.FaceCamera = true
		line.Color = ColorSequence.new(UI.Theme.World.GuideBeam)
		line.Transparency = NumberSequence.new(0.2)
		line.LightEmission = 0.6
		attachment0.Parent = rootPart
		attachment1.Parent = coin
		line.Parent = rootPart
	end
	local function aimBeam(wanted: boolean)
		local found = if wanted and player.Character
			then player.Character:FindFirstChild("HumanoidRootPart")
			else nil
		local rootPart = if found and found:IsA("BasePart") then found else nil
		local coin = if rootPart then nearestCoin(rootPart.Position) else nil
		if rootPart ~= beamFrom or coin ~= beamAt then
			beamFrom, beamAt = rootPart, coin
			beam:Clean()
			if rootPart and coin then
				beamTo(rootPart, coin)
			end
		end
	end

	local function refresh()
		local step = current()
		local hidden = step == nil or controller:IsModalOpen() or notified()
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
		aimBeam(step ~= nil and step.Id == COIN_STEP)
	end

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
		Destroy = function()
			trove:Destroy()
		end,
	}
end
