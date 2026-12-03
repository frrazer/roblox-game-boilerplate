--!strict

-- Short toasts low on the screen, built on the kit's Toasts stack (docs/design-system.md): never under the touch
-- Jump button or thumbstick, the HUD keys or the coin counter. Any system calls UIController:Notify(text),
-- screens call context.Notify(text), services call NotificationService:Send(player, text).
-- assets/ui/Notifications.model.json is an empty ScreenGui; the kit draws everything inside the safe area.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Trove = require(ReplicatedStorage.Packages.Trove)
local UI = require(script.Parent.Parent.Parent.Parent:WaitForChild("UI"))
local Types = require(script.Parent.Parent.Types)

local DURATION = 3
local MAX_VISIBLE = 4

local Notifications = {}

function Notifications.new(context: Types.Context, gui: ScreenGui): Types.Screen
	local trove = Trove.new()
	local root = trove:Add(UI.Mount(gui, UI.Theme.Layer.Toast))
	local toasts = trove:Add(UI.Toasts.new({ Root = root, Max = MAX_VISIBLE }))
	local controller = context.Controllers.UIController
	local function resize(modalOpen: boolean)
		toasts:SetMax(if modalOpen then 1 else MAX_VISIBLE)
	end
	trove:Connect(controller.ModalChanged, resize)
	resize(controller:IsModalOpen())
	-- Live timers only; each removes itself, so nothing accumulates (unlike trove:Add per toast).
	local timers: { [thread]: true } = {}

	trove:Connect(context.Controllers.UIController.Notified, function(text: string)
		local toast = toasts:Show(text)
		local timer: thread
		timer = task.delay(DURATION, function()
			timers[timer] = nil
			toast:Destroy()
		end)
		timers[timer] = true
	end)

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
			for timer in timers do
				task.cancel(timer)
			end
			table.clear(timers)
			trove:Destroy()
		end,
	}
end

return Notifications
